module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let ( let* ) = Result.bind

type session_steps = Stale_session.session_steps = {
  start_session : console:string -> (string, string) result;
  wait_for_daemon : root:string -> string -> Session_start.started;
  stop_session : root:string -> string -> owner:string -> (unit, string) result;
  daemon_mtime : unit -> float option;
  lease_holder : port:int -> string option;
}

let default_session_steps = Stale_session.session_steps_for ()

(* What a backend drives: a configured Switch capture (attaches to its watch
   session on Run), another console (takes its own claim), or a dry run. *)
type place =
  | Configured_switch of string
  | Claimed_console of string
  | Dry_run of Daemon_process.frames

let configured consoles (backend : Daemon_process.backend) =
  let same (c : Console_config.console) =
    match (backend, c.backend) with
    | Switch { serial = Some s; _ }, Switch { serial = Some s'; _ } -> s = s'
    | Mgba { port }, Mgba { port = p } -> port = p
    | _ -> false
  in
  List.find_opt same consoles

let place consoles (backend : Daemon_process.backend) =
  match (configured consoles backend, backend) with
  | Some c, Switch { serial = Some _; frames = Capture _ } ->
      Configured_switch c.id
  | Some c, _ -> Claimed_console c.id
  | None, Switch { serial = Some s; _ } ->
      Claimed_console (Claim.key_of_serial s)
  | None, Mgba { port } -> Claimed_console ("mgba-" ^ string_of_int port)
  | None, Switch { serial = None; frames } -> Dry_run frames

let console_id consoles backend =
  Option.map
    (fun (c : Console_config.console) -> c.id)
    (configured consoles backend)

let backend_of_console (c : Console_config.console) =
  match c.backend with
  | Switch { serial; capture = device; capture_fourcc = fourcc } ->
      Daemon_process.Switch { serial; frames = Capture { device; fourcc } }
  | Mgba { port } -> Daemon_process.Mgba { port }

let key consoles backend =
  match place consoles backend with
  | Configured_switch k | Claimed_console k -> Some k
  | Dry_run _ -> None

let run_id label =
  match Sys.getenv_opt Detach.run_id_env with
  | Some id when id <> "" -> id
  | _ -> Detach.stamped label

let series_label (info : Run_record.info) =
  match List.assoc_opt "program" info.program with
  | Some name -> name
  | None -> info.from_id ^ ".." ^ info.to_id

(* The exit code of a run stopped by a second Ctrl-C (128 + SIGINT). *)
let interrupted = 130

(* Ctrl-C in the holder's terminal: the first asks the holder or slot to stop,
   as gamepilot stop does; the second ends the process at once. *)
let on_ctrl_c target ~owner =
  Sys.Signal_handle
    (fun _ ->
      if Daemon_process.stop_asked target then exit interrupted
      else (
        Daemon_process.ask_stop target ~owner:(owner ^ " (Ctrl-C)");
        prerr_endline "[Console] stopping; Ctrl-C again to end at once"))

let with_existing_target target body =
  Live.with_run_stop
    ~requested:(fun () -> Daemon_process.stop_asked target)
    ~request:(fun () -> Daemon_process.ask_stop target ~owner:"the watch page")
    (fun () -> body target)

let run_with_ctrl_c ~release ~owner target body =
  let previous = Sys.signal Sys.sigint (on_ctrl_c target ~owner) in
  Fun.protect
    ~finally:(fun () ->
      Sys.set_signal Sys.sigint previous;
      release ())
    (fun () -> with_existing_target target body)

let busy_exit e =
  print_endline ("[Console] " ^ e);
  1

let announce k kind id =
  Printf.printf "[Console] %s: %s %s (stop: gamepilot stop %s)\n%!" k
    (R.kind_name kind) id id

let print_session_url (d : R.daemon) =
  match (d.watch_port, d.watch_token) with
  | Some port, Some token ->
      Watch_urls.print ~listen:(Watch_urls.default_listen ()) ~token ~port
  | _ -> ()

let ignored_watch_port_target (d : R.daemon) =
  match d.watch_port with
  | Some p -> Printf.sprintf "using session watch port %d" p
  | None -> "using the console's session"

let ignored_watch_port_msg k d requested =
  let target = ignored_watch_port_target d in
  Printf.sprintf
    "[Console] warning: --watch-port %d is ignored on attached Switch console \
     %s (%s)"
    requested k target

let warn_ignored_watch_port ~warn k (d : R.daemon) watch_port =
  Option.iter (fun p -> warn (ignored_watch_port_msg k d p)) watch_port

let clear_toggle ~root k =
  let had_toggle =
    match Console_claim.Keepawake_toggle.read ~root k with
    | Ok (Some _) -> true
    | Ok None | Error _ -> false
  in
  (match Console_claim.Keepawake_toggle.clear ~root k with
  | Ok () -> ()
  | Error e -> prerr_endline ("[Console] keep-awake toggle not cleared: " ^ e));
  had_toggle

let restore_keepawake_opt = function
  | None -> ()
  | Some port ->
      ignore (Daemon_keepawake.set ~port Daemon_run.default_keepawake)

(* A run applies its own keep-awake default again: the toggle a person put in
   force holds only until the next run (Console-Control.md, "Keep-awake"). *)
let end_toggle ?session_port ~root k = function
  | R.Session -> ()
  | R.Run -> if clear_toggle ~root k then restore_keepawake_opt session_port

let slot_busy_message key (info : Run_slot.info) =
  match info.kind with
  | Run_slot.Run ->
      Printf.sprintf "console %s is busy: run %s (by %s, PID %d)" key info.id
        info.owner info.pid
  | Run_slot.Hand ->
      Printf.sprintf "console %s is driven by %s (%s, PID %d)" key info.owner
        info.id info.pid

let acquire_slot ?run_folder ~root k ~id ~owner =
  match
    Run_slot.acquire ?run_folder ~root k ~kind:Run_slot.Run ~id ~owner ()
  with
  | Ok slot -> Ok slot
  | Error (Run_slot.Busy info) -> Error (slot_busy_message k info)
  | Error (Run_slot.Io e) -> Error e

let attach_on_console ?run_folder ~root ~steps ~keep_session ~watch_port ~warn k
    backend ~id ~busy body =
  let owner = Console_claim.Owner.current () in
  let override = Console_claim.Console_access.override_requested () in
  let ready =
    let* () = Console_claim.Console_access.admit ~root k ~owner ~override in
    let* slot = acquire_slot ?run_folder ~root k ~id ~owner in
    match Stale_session.ensure_daemon ~root ~steps ~keep_session ~owner k with
    | Ok daemon -> Ok (slot, daemon)
    | Error e ->
        Run_slot.release slot;
        Error e
  in
  match ready with
  | Error e -> busy e
  | Ok (slot, daemon) ->
      announce k R.Run id;
      warn_ignored_watch_port ~warn k daemon watch_port;
      print_session_url daemon;
      end_toggle ~session_port:daemon.port ~root k R.Run;
      let attached : Daemon_process.attached =
        {
          slot;
          port = daemon.port;
          watch_port = daemon.watch_port;
          watch_token = daemon.watch_token;
        }
      in
      run_with_ctrl_c
        ~release:(fun () -> Run_slot.release slot)
        ~owner
        (Daemon_process.attached attached backend)
        body

let claim_on_console ?args ~root k backend ~kind ~id ~busy body =
  let owner = Console_claim.Owner.current () in
  let override = Console_claim.Console_access.override_requested () in
  let ready =
    let* () = Console_claim.Console_access.admit ~root k ~owner ~override in
    Claim.take ?args ~root k ~kind ~id ~owner
  in
  match ready with
  | Error e -> busy e
  | Ok held ->
      announce k kind id;
      Left_daemon.end_left held;
      end_toggle ~root k kind;
      run_with_ctrl_c
        ~release:(fun () -> Claim.release held)
        ~owner
        (Daemon_process.claimed held backend)
        body

type inherited =
  | Inherited_claim of Claim.held
  | Inherited_target of Daemon_process.target

let inherited_hold : inherited option ref = ref None

let with_inherited hold f =
  let prev = !inherited_hold in
  inherited_hold := Some hold;
  Fun.protect ~finally:(fun () -> inherited_hold := prev) f

let with_inherited_claim held f = with_inherited (Inherited_claim held) f
let with_inherited_target target f = with_inherited (Inherited_target target) f

let resolve_existing ~held backend =
  match held with
  | Some h -> Some (Daemon_process.claimed h backend)
  | None -> (
      match !inherited_hold with
      | Some (Inherited_claim h) -> Some (Daemon_process.claimed h backend)
      | Some (Inherited_target t) -> Some t
      | None -> None)

type attach_options = {
  daemon : string option;
  keep_session : bool;
  watch_port : int option;
}

let scoped_attach : attach_options ref =
  ref { daemon = None; keep_session = false; watch_port = None }

let with_attach_options ?daemon ?keep_session ?watch_port f =
  let prev = !scoped_attach in
  let next =
    {
      daemon = (if Option.is_some daemon then daemon else prev.daemon);
      keep_session = Option.value keep_session ~default:prev.keep_session;
      watch_port =
        (if Option.is_some watch_port then watch_port else prev.watch_port);
    }
  in
  scoped_attach := next;
  Fun.protect ~finally:(fun () -> scoped_attach := prev) f

let acquire_and_run ?root ?consoles ~attach ?daemon ?keep_session ?watch_port
    ~warn ?session_steps ?run_folder ?args backend ~kind ~id ~busy body =
  let root = Option.value root ~default:(Claim.default_root ()) in
  let scoped = !scoped_attach in
  let daemon = if Option.is_some daemon then daemon else scoped.daemon in
  let keep_session = Option.value keep_session ~default:scoped.keep_session in
  let watch_port =
    if Option.is_some watch_port then watch_port else scoped.watch_port
  in
  let steps =
    Option.value session_steps
      ~default:(Stale_session.session_steps_for ?daemon ())
  in
  let* consoles =
    Option.fold ~none:(Console_config.load ()) ~some:Result.ok consoles
  in
  match (place consoles backend, kind) with
  | Dry_run frames, _ -> Ok (body (Daemon_process.dry_run frames))
  | Configured_switch k, R.Run when attach ->
      Ok
        (attach_on_console ?run_folder ~root ~steps ~keep_session ~watch_port
           ~warn k backend ~id ~busy body)
  | (Configured_switch k | Claimed_console k), _ ->
      Ok (claim_on_console ?args ~root k backend ~kind ~id ~busy body)

let with_target ?held ?root ?consoles ?(attach = true) ?daemon ?keep_session
    ?watch_port ?(warn = prerr_endline) ?session_steps ?run_folder ?args backend
    ~kind ~id ~busy body =
  match resolve_existing ~held backend with
  | Some target -> Ok (with_existing_target target body)
  | None ->
      acquire_and_run ?root ?consoles ~attach ?daemon ?keep_session ?watch_port
        ~warn ?session_steps ?run_folder ?args backend ~kind ~id ~busy body
