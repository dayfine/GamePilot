module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let ( let* ) = Result.bind

type session_steps = {
  start_session : console:string -> (string, string) result;
  wait_for_daemon : root:string -> string -> Session_start.started;
}

let session_start_timeout_s = 15.

let default_session_steps =
  {
    start_session =
      (fun ~console ->
        Result.map snd
          (Session_start.detached ~exe:Sys.executable_name
             ~runs_dir:(Run_record.default_runs_dir ())
             ~console []));
    wait_for_daemon =
      (fun ~root key ->
        Session_start.wait_for_daemon ~root key
          ~timeout_s:session_start_timeout_s);
  }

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

let is_hub_session (h : R.holder) =
  h.kind = R.Session
  && String.starts_with ~prefix:Session_handover.hub_session_prefix h.id

let claim_busy_message key (h : R.holder) =
  Printf.sprintf "console %s is held by %s %s (by %s, PID %d)" key
    (R.kind_name h.kind) h.id h.owner h.pid

let slot_busy_message key (info : Run_slot.info) =
  match info.kind with
  | Run_slot.Run ->
      Printf.sprintf "console %s is busy: run %s (by %s, PID %d)" key info.id
        info.owner info.pid
  | Run_slot.Hand ->
      Printf.sprintf "console %s is driven by %s (%s, PID %d)" key info.owner
        info.id info.pid

let wait_session ~root ~steps k ~log_hint =
  match steps.wait_for_daemon ~root k with
  | Session_start.Up ({ daemon = Some d; _ } as h) ->
      if is_hub_session h then Error (claim_busy_message k h) else Ok d
  | Session_start.Up { daemon = None; _ } | Session_start.Timed_out ->
      let detail =
        match log_hint with
        | Some log -> Printf.sprintf "; its output: %s" log
        | None -> ""
      in
      Error
        (Printf.sprintf "console %s: no session daemon within %.0f s%s" k
           session_start_timeout_s detail)
  | Session_start.Taken h -> Error (claim_busy_message k h)

let ensure_session_daemon ~root ~steps k =
  match Claim.read ~root k with
  | Claim.Held { holder = { kind = R.Session; daemon = Some d; _ } as h; _ }
    when not (is_hub_session h) ->
      Ok d
  | Claim.Held { holder = { kind = R.Session; daemon = None; _ } as h; _ }
    when not (is_hub_session h) ->
      wait_session ~root ~steps k ~log_hint:None
  | Claim.Free ->
      let* log = steps.start_session ~console:k in
      wait_session ~root ~steps k ~log_hint:(Some log)
  | Claim.Held { holder; _ } -> Error (claim_busy_message k holder)
  | Claim.Held_unread e -> Error e

let acquire_slot ?run_folder ~root k ~id ~owner =
  match
    Run_slot.acquire ?run_folder ~root k ~kind:Run_slot.Run ~id ~owner ()
  with
  | Ok slot -> Ok slot
  | Error (Run_slot.Busy info) -> Error (slot_busy_message k info)
  | Error (Run_slot.Io e) -> Error e

let attach_on_console ?run_folder ~root ~steps k backend ~id ~busy body =
  let owner = Console_claim.Owner.current () in
  let override = Console_claim.Console_access.override_requested () in
  let ready =
    let* () = Console_claim.Console_access.admit ~root k ~owner ~override in
    let* daemon = ensure_session_daemon ~root ~steps k in
    let* slot = acquire_slot ?run_folder ~root k ~id ~owner in
    Ok (slot, daemon)
  in
  match ready with
  | Error e -> busy e
  | Ok (slot, daemon) ->
      announce k R.Run id;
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

let run_claimed ~handover ~stopped ~held ~owner backend body =
  Fun.protect
    ~finally:(fun () -> Session_handover.give_back handover stopped)
    (fun () ->
      run_with_ctrl_c
        ~release:(fun () -> Claim.release held)
        ~owner
        (Daemon_process.claimed held backend)
        body)

let claim_on_console ?args ~root ~handover k backend ~kind ~id ~busy body =
  let owner = Console_claim.Owner.current () in
  let override = Console_claim.Console_access.override_requested () in
  let ready =
    let* () = Console_claim.Console_access.admit ~root k ~owner ~override in
    Session_handover.take handover ?args ~root k ~kind ~id ~owner
  in
  match ready with
  | Error e -> busy e
  | Ok (held, stopped) ->
      announce k kind id;
      Left_daemon.end_left held;
      end_toggle ~root k kind;
      run_claimed ~handover ~stopped ~held ~owner backend body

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

let acquire_and_run ?root ?consoles ?handover ~attach ?session_steps ?run_folder
    ?args backend ~kind ~id ~busy body =
  let root = Option.value root ~default:(Claim.default_root ()) in
  let steps = Option.value session_steps ~default:default_session_steps in
  let ho =
    Option.value handover ~default:(Session_handover.console_steps ~root)
  in
  let* consoles =
    Option.fold ~none:(Console_config.load ()) ~some:Result.ok consoles
  in
  let should_attach = attach && Option.is_none handover in
  match (place consoles backend, kind) with
  | Dry_run frames, _ -> Ok (body (Daemon_process.dry_run frames))
  | Configured_switch k, R.Run when should_attach ->
      Ok (attach_on_console ?run_folder ~root ~steps k backend ~id ~busy body)
  | (Configured_switch k | Claimed_console k), _ ->
      Ok
        (claim_on_console ?args ~root ~handover:ho k backend ~kind ~id ~busy
           body)

let with_target ?held ?root ?consoles ?handover ?(attach = true) ?session_steps
    ?run_folder ?args backend ~kind ~id ~busy body =
  match resolve_existing ~held backend with
  | Some target -> Ok (with_existing_target target body)
  | None ->
      acquire_and_run ?root ?consoles ?handover ~attach ?session_steps
        ?run_folder ?args backend ~kind ~id ~busy body
