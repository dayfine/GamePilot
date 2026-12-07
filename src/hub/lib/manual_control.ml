module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let ( let* ) = Result.bind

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

type timing = { idle_ms : int; start_ms : int }

let default_timing = { idle_ms = 300_000; start_ms = 20_000 }
let hub_session_prefix = "hub-manual-"

(* One console being driven: through the session [session]. *)
type entry = {
  mutable session : string;
  ours : bool;  (** the hub started it, so leaving stops it *)
  mutable started_ms : int;
  mutable retried : bool;  (** its session was started a second time *)
  mutable error : string option;  (** why its session failed to come up *)
  mutable last_press_ms : int option;
  mutable seen_up : bool;  (** its session has been seen with a daemon up *)
  mutable leaving : bool;
      (** left while its session was starting: stopped once it is up *)
  mutable driven_port : int option;  (** its lease is held until the end *)
}

type t = {
  access : Manual_access.access;
  steps : console_steps;
  timing : timing;
  entries : (string, entry) Hashtbl.t;
}

type action = Start | Press | Stick | Leave

let http_bad_request = 400
let http_conflict = 409
let http_unavailable = 503
let conflict why = Error (http_conflict, why)
let ours session = String.starts_with ~prefix:hub_session_prefix session

let new_entry ?(seen_up = false) t ~session ~ours =
  {
    session;
    ours;
    started_ms = t.steps.now_ms ();
    retried = false;
    error = None;
    last_press_ms = None;
    seen_up;
    leaving = false;
    driven_port = None;
  }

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
      | _ -> None)
  | _ -> None

(* What the claim says of a driven console now. *)
type phase = Driving of R.daemon | Starting | Failed of string | Gone

let fail e why =
  e.error <- Some why;
  Failed why

(* The hub's session ended before its daemon came up: started once more, then
   failed with why. *)
let ended_early t console e =
  if e.leaving then Gone
  else if e.retried then fail e (t.steps.start_error console)
  else
    match t.steps.start_session console with
    | Error why -> fail e why
    | Ok session ->
        e.session <- session;
        e.started_ms <- t.steps.now_ms ();
        e.retried <- true;
        Starting

(* No daemon up yet for the console's entry. *)
let waiting t console e =
  let fresh = t.steps.now_ms () - e.started_ms < t.timing.start_ms in
  if (not e.ours) || e.seen_up then Gone
  else if not (t.steps.session_running console) then ended_early t console e
  else if fresh then Starting
  else Gone

let claim_phase t console e =
  match Manual_claim.daemon ~session:e.session (t.steps.read_claim console) with
  | Up d ->
      e.seen_up <- true;
      Driving d
  | Not_up -> waiting t console e
  | Other_holder -> Gone

let phase t console e =
  match e.error with Some why -> Failed why | None -> claim_phase t console e

let int_or_null = function Some n -> `Int n | None -> `Null

let console_json t console e =
  let state, watch_port =
    match phase t console e with
    | _ when e.leaving -> ("leaving", None)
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

(* Forgets a console, giving back the lease its inputs held. *)
let forget t console e =
  Option.iter (fun port -> t.steps.release ~port) e.driven_port;
  e.driven_port <- None;
  Hashtbl.remove t.entries console

let start t console =
  let live e =
    match phase t console e with
    | Driving _ | Starting -> true
    | Failed _ | Gone -> false
  in
  match Hashtbl.find_opt t.entries console with
  | Some e when live e ->
      e.leaving <- false;
      Ok (console_json t console e)
  | stale ->
      Option.iter (forget t console) stale;
      let* e = take t console in
      Hashtbl.replace t.entries console e;
      Ok (console_json t console e)

(* Stops driving: the hub's own session is stopped, at once when it is up,
   else once it comes up (the sweep). *)
let end_entry t console e =
  match phase t console e with
  | Starting when e.ours -> e.leaving <- true
  | Driving _ when e.ours ->
      forget t console e;
      t.steps.stop_session console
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

let handle t console action ~body =
  match action with
  | Start -> start t console
  | Press -> press t console body
  | Stick -> stick t console body
  | Leave -> leave t console

let idle t e =
  let last = Option.value e.last_press_ms ~default:e.started_ms in
  t.steps.now_ms () - last > t.timing.idle_ms

(* Whether the sweep ends driving a console: left and its session now up, idle
   too long, or its session gone. *)
let ends t console e =
  match phase t console e with
  | Gone -> true
  | Driving _ -> e.leaving || idle t e
  | Failed _ -> idle t e
  | Starting -> (not e.leaving) && idle t e

let sweep t =
  Hashtbl.fold
    (fun console e acc -> if ends t console e then (console, e) :: acc else acc)
    t.entries []
  |> List.iter (fun (console, e) -> end_entry t console e)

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
