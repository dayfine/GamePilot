module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let ( let* ) = Result.bind

type console_steps = {
  read_claim : string -> Claim.state;
  list_claims : unit -> (string * Claim.state) list;
  admit : string -> (unit, string) result;
  start_session : string -> (string, string) result;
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
  session : string;
  ours : bool;  (** the hub started it, so leaving stops it *)
  started_ms : int;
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
type phase = Driving of R.daemon | Starting | Gone

let phase t console e =
  let waiting () =
    let fresh = t.steps.now_ms () - e.started_ms < t.timing.start_ms in
    if e.ours && (not e.seen_up) && fresh then Starting else Gone
  in
  match t.steps.read_claim console with
  | Held { holder = { kind = R.Session; id; daemon; _ }; _ } when id = e.session
    -> (
      match daemon with
      | Some d ->
          e.seen_up <- true;
          Driving d
      | None -> waiting ())
  | Free | Held_unread _ -> waiting ()
  | Held _ -> Gone

let int_or_null = function Some n -> `Int n | None -> `Null

let console_json t console e =
  let state, watch_port =
    match phase t console e with
    | _ when e.leaving -> ("leaving", None)
    | Driving d -> ("driving", d.watch_port)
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
    ]

let held_by (h : R.holder) =
  Printf.sprintf "%s %s (%s)" (R.kind_name h.kind) h.id h.owner

(* The entry for driving a console nobody drives yet, from its claim. *)
let take t console =
  let admitted () =
    Result.map_error (fun e -> (http_conflict, e)) (t.steps.admit console)
  in
  match t.steps.read_claim console with
  | Held { holder = { kind = R.Run; _ } as h; _ } ->
      conflict
        (Printf.sprintf "console %s is held by %s: stop it to drive by hand"
           console (held_by h))
  | Held { holder = { kind = R.Session; daemon = None; _ }; _ } ->
      conflict ("console " ^ console ^ "'s session has no daemon up; try again")
  | Held { holder = { kind = R.Session; id; _ }; _ } ->
      let* () = admitted () in
      Ok (new_entry t ~session:id ~ours:(ours id))
  | Held_unread e -> conflict ("console " ^ console ^ " is held: " ^ e)
  | Free ->
      let* () = admitted () in
      let* session =
        Result.map_error
          (fun e -> (http_conflict, e))
          (t.steps.start_session console)
      in
      Ok (new_entry t ~session ~ours:true)

(* Forgets a console, giving back the lease its inputs held. *)
let forget t console e =
  Option.iter (fun port -> t.steps.release ~port) e.driven_port;
  e.driven_port <- None;
  Hashtbl.remove t.entries console

let start t console =
  match Hashtbl.find_opt t.entries console with
  | Some e when phase t console e <> Gone ->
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
  | Driving _ | Starting | Gone -> forget t console e

let leave t console =
  let found = Hashtbl.find_opt t.entries console in
  Option.iter (end_entry t console) found;
  Ok (`Assoc [ ("console", `String console); ("left", `Bool (found <> None)) ])

let button_of_body body =
  let named =
    match Repo_io.Json_file.of_string body with
    | Ok (`Assoc fields) -> (
        match List.assoc_opt "button" fields with
        | Some (`String b) -> Wire.button_of_string b
        | _ -> None)
    | Ok _ | Error _ -> None
  in
  Option.to_result named
    ~none:(http_bad_request, "expected {\"button\": NAME}, a protocol button")

let tap_json console button (d : Wire.batch_done) =
  `Assoc
    [
      ("console", `String console);
      ("button", `String (Wire.string_of_button button));
      ("batch_id", `String d.batch_id);
      ("seq", `Int d.seq);
      ("t_ms", `Float d.t_ms);
    ]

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
  let* button = button_of_body body in
  let* done_ = send t console (fun port -> t.steps.tap ~port button) in
  Ok (tap_json console button done_)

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
