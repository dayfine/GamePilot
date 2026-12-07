module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let ( let* ) = Result.bind

open Manual_entry

type console_steps = {
  read_claim : string -> Claim.state;
  list_claims : unit -> (string * Claim.state) list;
  admit : string -> (unit, string) result;
  start_session : string -> (string, string) result;
  session_running : string -> bool;
  start_error : string -> string;
  stop_session : string -> unit;
  tap : port:int -> Wire.button -> (Wire.batch_done, string) result;
  tilt :
    port:int ->
    Daemon_tap.side ->
    Wire.stick ->
    hold_ms:int ->
    (Wire.batch_done, string) result;
  release : port:int -> unit;
  now_ms : unit -> int;
}

type timing = { idle_ms : int; start_ms : int; watch_ms : int }

let default_timing = { idle_ms = 300_000; start_ms = 20_000; watch_ms = 30_000 }
let hub_session_prefix = Live_run.Session_handover.hub_session_prefix

type t = {
  access : Manual_access.access;
  steps : console_steps;
  timing : timing;
  entries : (string, Manual_entry.t) Hashtbl.t;
}

type action = Start | Press | Stick | Leave | Watch

let http_bad_request = 400
let http_conflict = 409
let http_unavailable = 503
let conflict why = Error (http_conflict, why)
let ours session = String.starts_with ~prefix:hub_session_prefix session

let new_entry ?seen_up t ~session ~ours =
  Manual_entry.make ?seen_up ~now_ms:(t.steps.now_ms ()) ~session ~ours ()

let adopt t (console, (state : Claim.state)) =
  match state with
  | Held { holder = { kind = R.Session; id; _ }; _ } when ours id ->
      Hashtbl.replace t.entries console
        (new_entry ~seen_up:true t ~session:id ~ours:true)
  | _ -> ()

let create ?(timing = default_timing) access steps =
  let t = { access; steps; timing; entries = Hashtbl.create 2 } in
  List.iter (adopt t) (steps.list_claims ());
  t

let access t = t.access

let action_of_path path =
  match String.split_on_char '/' path with
  | [ ""; "api"; "consoles"; id; "manual"; verb ] when id <> "" -> (
      match verb with
      | "start" -> Some (id, Start)
      | "press" -> Some (id, Press)
      | "stick" -> Some (id, Stick)
      | "stop" -> Some (id, Leave)
      | "watch" -> Some (id, Watch)
      | _ -> None)
  | _ -> None

let entry_steps t console : Manual_entry.steps =
  {
    read_claim = (fun () -> t.steps.read_claim console);
    session_running = (fun () -> t.steps.session_running console);
    start_error = (fun () -> t.steps.start_error console);
    start_session = (fun () -> t.steps.start_session console);
    now_ms = t.steps.now_ms;
    start_ms = t.timing.start_ms;
  }

let phase t console e = Manual_entry.phase (entry_steps t console) e
let int_or_null = function Some n -> `Int n | None -> `Null

let console_json t console e =
  let state, watch_port =
    match phase t console e with
    | _ when e.leaving -> ("leaving", None)
    | Driving d when e.watched_ms <> None -> ("watching", d.watch_port)
    | Driving d -> ("driving", d.watch_port)
    | Failed _ -> ("failed", None)
    | Starting | Gone -> ("starting", None)
  in
  `Assoc
    [
      ("console", `String console);
      ("state", `String state);
      ("session", `String e.session);
      ("ours", `Bool e.ours);
      ("watch_port", int_or_null watch_port);
      ("last_press_ms", int_or_null e.last_press_ms);
      ("error", Option.fold ~none:`Null ~some:(fun s -> `String s) e.error);
    ]

(* The entry for driving a console nobody drives yet, from its claim. *)
let take t console =
  let refused r = Result.map_error (fun e -> (http_conflict, e)) r in
  let* how =
    refused (Manual_claim.takeable console (t.steps.read_claim console))
  in
  let* () = refused (t.steps.admit console) in
  match how with
  | Session id -> Ok (new_entry t ~session:id ~ours:(ours id))
  | Free ->
      let* session = refused (t.steps.start_session console) in
      Ok (new_entry t ~session ~ours:true)

(* Gives back the lease the console's inputs held. *)
let give_back t e =
  Option.iter (fun port -> t.steps.release ~port) e.driven_port;
  e.driven_port <- None

let forget t console e =
  give_back t e;
  Hashtbl.remove t.entries console

let stop t console e =
  forget t console e;
  t.steps.stop_session console

let start t console =
  let live e =
    match phase t console e with
    | Driving _ | Starting -> true
    | Failed _ | Gone -> false
  in
  match Hashtbl.find_opt t.entries console with
  | Some e when live e ->
      e.leaving <- false;
      e.watched_ms <- None;
      Ok (console_json t console e)
  | stale ->
      Option.iter (forget t console) stale;
      let* e = take t console in
      Hashtbl.replace t.entries console e;
      Ok (console_json t console e)

(* Stops driving: the hub's own session, once up, is kept for its watch page;
   left while starting, it is stopped once up (the sweep). *)
let end_entry t console e =
  match phase t console e with
  | Starting when e.ours -> e.leaving <- true
  | Driving _ when e.ours ->
      give_back t e;
      e.watched_ms <- Some (t.steps.now_ms ())
  | Driving _ | Starting | Failed _ | Gone -> forget t console e

let leave t console =
  let found = Hashtbl.find_opt t.entries console in
  Option.iter (end_entry t console) found;
  Ok (`Assoc [ ("console", `String console); ("left", `Bool (found <> None)) ])

(* The RPC port of the daemon driving the console, for a tap or a tilt. *)
let driven_port t console =
  let* e =
    Option.to_result
      (Hashtbl.find_opt t.entries console)
      ~none:(http_conflict, "console " ^ console ^ " is not driven: start first")
  in
  match phase t console e with
  | Starting ->
      Error (http_unavailable, "console " ^ console ^ "'s session is starting")
  | Gone ->
      forget t console e;
      conflict ("console " ^ console ^ "'s session has ended")
  | Failed why -> conflict why
  | Driving _ when e.watched_ms <> None ->
      conflict ("console " ^ console ^ " was left: take control first")
  | Driving d -> Ok (e, d.port)

(* Sends one input to the console's daemon and marks the console pressed. *)
let send t console send_to_port =
  let* e, port = driven_port t console in
  (* A new daemon on the console: the old one's lease is given back. *)
  (match e.driven_port with
  | Some old when old <> port -> t.steps.release ~port:old
  | Some _ | None -> ());
  e.driven_port <- Some port;
  let* done_ =
    Result.map_error (fun e -> (http_conflict, e)) (send_to_port port)
  in
  e.last_press_ms <- Some (t.steps.now_ms ());
  Ok done_

let press t console body =
  let* button =
    Result.map_error (fun e -> (http_bad_request, e)) (Tap_request.of_body body)
  in
  let* done_ = send t console (fun port -> t.steps.tap ~port button) in
  Ok (Tap_request.done_json ~console button done_)

let stick t console body =
  let* r =
    Result.map_error
      (fun e -> (http_bad_request, e))
      (Stick_request.of_body body)
  in
  let* done_ =
    send t console (fun port ->
        t.steps.tilt ~port r.side r.tilt ~hold_ms:r.hold_ms)
  in
  Ok (Stick_request.done_json ~console r done_)

(* The console's watch page is open: a left session is kept for it. *)
let watch t console =
  match Hashtbl.find_opt t.entries console with
  | None -> Ok (`Assoc [ ("console", `String console); ("state", `Null) ])
  | Some e ->
      if e.watched_ms <> None then e.watched_ms <- Some (t.steps.now_ms ());
      Ok (console_json t console e)

let handle t console action ~body =
  match action with
  | Start -> start t console
  | Press -> press t console body
  | Stick -> stick t console body
  | Leave -> leave t console
  | Watch -> watch t console

let idle t e =
  let last = Option.value e.last_press_ms ~default:e.started_ms in
  t.steps.now_ms () - last > t.timing.idle_ms

let unwatched t w = t.steps.now_ms () - w > t.timing.watch_ms

(* The sweep's step for one console: what ended, left or went unwatched. *)
let sweep_entry t console e =
  match (phase t console e, e.watched_ms) with
  | Gone, _ -> forget t console e
  | Driving _, Some w -> if unwatched t w then stop t console e
  | Driving _, None when e.leaving -> stop t console e
  | Driving _, None -> if idle t e then end_entry t console e
  | Failed _, _ -> if idle t e then forget t console e
  | Starting, _ -> if (not e.leaving) && idle t e then end_entry t console e

let sweep t =
  Hashtbl.fold (fun console e acc -> (console, e) :: acc) t.entries []
  |> List.iter (fun (console, e) -> sweep_entry t console e)

let status_json t caller =
  let access = Option.map (fun t -> t.access) t in
  let consoles =
    match t with
    | None -> []
    | Some t ->
        Hashtbl.fold (fun c e acc -> (c, e) :: acc) t.entries []
        |> List.sort (fun (a, _) (b, _) -> String.compare a b)
        |> List.map (fun (c, e) -> console_json t c e)
  in
  `Assoc
    [
      ( "access",
        `String (Option.fold ~none:"off" ~some:Manual_access.access_name access)
      );
      ("allowed", `Bool (Manual_access.may_drive access caller));
      ("consoles", `List consoles);
    ]
