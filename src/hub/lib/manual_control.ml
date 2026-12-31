module Claim = Console_claim.Claim

let ( let* ) = Result.bind

open Manual_entry

type console_steps = {
  read_claim : string -> Claim.state;
  admit : string -> (unit, string) result;
  acquire_slot : string -> (unit, string) result;
  release_slot : string -> unit;
  slot_stop_requested : string -> bool;
  start_session : string -> (string, string) result;
  session_running : string -> bool;
  start_error : string -> string;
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

type t = {
  access : Manual_access.access;
  steps : console_steps;
  timing : timing;
  entries : (string, Manual_entry.t) Hashtbl.t;
}

type action = Start | Press | Stick | Leave

let http_bad_request = 400
let http_conflict = 409
let http_unavailable = 503
let conflict why = Error (http_conflict, why)

let new_entry ~seen_up t ~session =
  Manual_entry.make ~seen_up ~now_ms:(t.steps.now_ms ()) ~session ()

let create ?(timing = default_timing) access steps =
  { access; steps; timing; entries = Hashtbl.create 2 }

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
    | Driving d -> ("driving", d.watch_port)
    | Failed _ ->
        t.steps.release_slot console;
        ("failed", None)
    | Starting | Gone -> ("starting", None)
  in
  `Assoc
    [
      ("console", `String console);
      ("state", `String state);
      ("session", `String e.session);
      ("watch_port", int_or_null watch_port);
      ("last_press_ms", int_or_null e.last_press_ms);
      ("error", Option.fold ~none:`Null ~some:(fun s -> `String s) e.error);
    ]

(* The entry for driving a console nobody drives yet, holding its hand slot. *)
let take t console =
  let refused r = Result.map_error (fun e -> (http_conflict, e)) r in
  let* how =
    refused (Manual_claim.takeable console (t.steps.read_claim console))
  in
  let* () = refused (t.steps.admit console) in
  let* () = refused (t.steps.acquire_slot console) in
  match how with
  | Session id -> Ok (new_entry ~seen_up:true t ~session:id)
  | Free -> (
      match t.steps.start_session console with
      | Ok session -> Ok (new_entry ~seen_up:false t ~session)
      | Error why ->
          t.steps.release_slot console;
          conflict why)

(* Gives back the lease the console's inputs held. *)
let give_back t e =
  Option.iter (fun port -> t.steps.release ~port) e.driven_port;
  e.driven_port <- None

let forget t console e =
  give_back t e;
  t.steps.release_slot console;
  Hashtbl.remove t.entries console

let entry_live t console e =
  (not (t.steps.slot_stop_requested console))
  &&
  match phase t console e with
  | Driving _ | Starting -> true
  | Failed _ | Gone -> false

let start t console =
  match Hashtbl.find_opt t.entries console with
  | Some e when entry_live t console e -> Ok (console_json t console e)
  | stale ->
      Option.iter (forget t console) stale;
      let* e = take t console in
      Hashtbl.replace t.entries console e;
      Ok (console_json t console e)

let leave t console =
  let found = Hashtbl.find_opt t.entries console in
  Option.iter (forget t console) found;
  Ok (`Assoc [ ("console", `String console); ("left", `Bool (found <> None)) ])

(* The RPC port of the daemon driving the console, for a tap or a tilt. *)
let driven_port t console =
  let* e =
    Option.to_result
      (Hashtbl.find_opt t.entries console)
      ~none:(http_conflict, "console " ^ console ^ " is not driven: start first")
  in
  if t.steps.slot_stop_requested console then (
    forget t console e;
    conflict ("console " ^ console ^ " was stopped"))
  else
    match phase t console e with
    | Starting ->
        Error (http_unavailable, "console " ^ console ^ "'s session is starting")
    | Gone ->
        forget t console e;
        conflict ("console " ^ console ^ "'s session has ended")
    | Failed why ->
        t.steps.release_slot console;
        conflict why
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

(* The sweep's step for one console: stopped, gone, failed or idle. *)
let sweep_entry t console e =
  if t.steps.slot_stop_requested console then forget t console e
  else
    match phase t console e with
    | Gone -> forget t console e
    | Failed _ ->
        t.steps.release_slot console;
        if idle t e then forget t console e
    | Driving _ | Starting -> if idle t e then forget t console e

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
