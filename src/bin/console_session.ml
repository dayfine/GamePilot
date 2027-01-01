(* Shared manual console daemon session for [gamepilot console watch|park|resume]
   and [gamepilot ctl --console ID]: starts a daemon for a configured console
   using its configured [watch_port] and registers it in the watch hub registry
   ([--registry <runs_dir>/.watch]) so manual sessions appear on the watch page
   and hub with zero extra flags. [console watch] starts the console's session
   detached and exits (Live_run.Session_start); with --foreground it is that
   session. *)

module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let ( let* ) = Result.bind

type options = {
  daemon : string;
  runs_dir : string;
  log_dir : string option;
  config : string option;
  port : int;
  watch_port : int option;
  listen : string option;
}

let defaults ?(port = 0) () =
  {
    daemon = Repo_io.Repo_files.default_daemon ();
    runs_dir = Run_record.default_runs_dir ();
    log_dir = None;
    config = None;
    port;
    watch_port = None;
    listen = None;
  }

let watch_for_console (o : options) (c : Console_config.console) =
  let watch : Daemon_process.watch =
    {
      listen = Option.value o.listen ~default:(Watch_urls.default_listen ());
      port = Console_config.effective_watch_port ~explicit:o.watch_port c;
      token = Watch_urls.new_token ();
      registry = Filename.concat o.runs_dir ".watch";
    }
  in
  Watch_hub.for_runs_dir ~daemon:o.daemon ~runs_dir:o.runs_dir (Some watch)

let announce (c : Console_config.console) watch (d : Daemon_process.t) =
  Printf.printf "[Console] %s (%s): daemon rpc port %d\n%!" c.id c.name d.port;
  match (watch, d.watch_port) with
  | Some (w : Daemon_process.watch), Some port ->
      Watch_urls.print ~listen:w.listen ~token:w.token ~port
  | _ -> ()

(* The daemon in its run folder [dir]: the hub shows each console's screen and
   past session record from its own run folder. *)
let start_for_console (o : options) ?(flags = []) ~checkpoint ~dir
    (c : Console_config.console) target =
  let watch = watch_for_console o c in
  let file name = Filename.concat dir name in
  let* d =
    Daemon_process.start ?watch ~flags ~daemon:o.daemon ~target ~port:o.port
      ~wire_log:(file "wire.jsonl") ~out_file:(file "daemon.out") ~checkpoint ()
  in
  announce c watch d;
  Ok d

(* The body on the configured console, its claim held meanwhile: the key is
   the console's ID (Console_hold); exit code 1 when it is busy. *)
let on_console ?args (o : options) ~console_id ~kind ~id body =
  let* c = Console_config.resolve ?path:o.config console_id in
  Result.join
    (Console_hold.with_target ~consoles:[ c ] ?args
       (Console_hold.backend_of_console c)
       ~kind ~id:(Console_hold.run_id id)
       ~busy:(fun e -> Ok (Console_hold.busy_exit e))
       (body c))

let temp_log_dir (o : options) =
  Option.value o.log_dir ~default:(Filename.get_temp_dir_name ())

let with_own_console (o : options) ~checkpoint (c : Console_config.console)
    target body =
  let dir =
    Daemon_process.session_folder ~log_dir:(temp_log_dir o)
      (checkpoint ^ "-" ^ c.id)
  in
  let* d = start_for_console o ~checkpoint ~dir c target in
  Fun.protect ~finally:(fun () -> Daemon_process.stop d) (fun () -> body d.port)

(* The folder is the checkpoint's on this console: parks on two consoles at
   once keep apart. *)
let with_console (o : options) ~console_id ~checkpoint body =
  let run c target =
    match Daemon_process.target_session target with
    | Some session -> body session.port
    | None -> with_own_console o ~checkpoint c target body
  in
  on_console o ~console_id ~kind:Console_claim.Claim_record.Run ~id:checkpoint
    run

(* A hand session gets its own run folder under [runs_dir] (unless --log-dir
   overrides it) so the hub's past-run page links its inputs.tsv and recorded
   frames once it ends, and records frames only while a client drives. *)
let watch_folder (o : options) (c : Console_config.console) =
  match o.log_dir with
  | Some log_dir ->
      Ok (Daemon_process.session_folder ~log_dir ("manual-" ^ c.id))
  | None ->
      Result.map
        (fun (r : Run_record.t) -> r.dir)
        (Run_record.create ~runs_dir:o.runs_dir ~checkpoint:c.id ~mode:"manual")

let run_watch (o : options) (c : Console_config.console) target =
  let checkpoint = "manual-" ^ c.id in
  let* dir = watch_folder o c in
  let* d =
    start_for_console o ~flags:[ "--record-on-input" ] ~checkpoint ~dir c target
  in
  let port_flag =
    if d.port = Live.default_port then ""
    else Printf.sprintf " --port %d" d.port
  in
  Printf.printf "[Console] control with: gamepilot ctl%s COMMAND\n%!" port_flag;
  let disk_monitor =
    Run_record.Disk_floor.create_monitor ~runs_dir:o.runs_dir ()
  in
  let until () =
    Option.iter
      (fun msg -> prerr_endline ("[Console] " ^ msg))
      (Run_record.Disk_floor.poll_monitor ~now_s:(Unix.gettimeofday ())
         disk_monitor);
    Daemon_process.stop_asked target
  in
  Daemon_process.wait ~until d;
  Ok 0

(* The session process: the claim and its daemon held until the daemon ends,
   the process is told to stop, or anyone asks the claim to stop. [flags] are
   its own arguments, recorded in its claim. *)
let watch_console (o : options) ~console_id ~flags =
  on_console o ~console_id
    ~args:(Live_run.Session_start.own_flags flags)
    ~kind:Console_claim.Claim_record.Session ~id:Live_run.Session_start.id_label
    (run_watch o)

let session_start_s = 15.

let print_page (o : options) (d : R.daemon) =
  Printf.printf "[Console] daemon rpc port %d\n%!" d.port;
  match (d.watch_port, d.watch_token) with
  | Some port, Some token ->
      let listen =
        Option.value o.listen ~default:(Watch_urls.default_listen ())
      in
      Watch_urls.print ~listen ~token ~port
  | _ -> ()

let print_session (o : options) (c : Console_config.console) (h : R.holder) =
  Printf.printf "[Console] %s (%s): session %s (stop: gamepilot stop %s)\n%!"
    c.id c.name h.id h.id;
  match h.daemon with
  | None -> print_endline "[Console] its daemon is starting"
  | Some d -> print_page o d

let held_by key (h : R.holder) =
  Console_hold.busy_exit
    (Printf.sprintf "console %s is held by %s %s (%s)" key (R.kind_name h.kind)
       h.id h.owner)

let start_session (o : options) ~root ~key c flags =
  let* id, log =
    Live_run.Session_start.detached ~exe:Sys.executable_name
      ~runs_dir:o.runs_dir ~console:c.Console_config.id
      (Live_run.Session_start.own_flags flags)
  in
  match
    Live_run.Session_start.wait_for_daemon ~root key ~timeout_s:session_start_s
  with
  | Up h ->
      print_session o c h;
      Ok 0
  | Taken h -> Ok (held_by key h)
  | Timed_out ->
      Error
        (Printf.sprintf "session %s did not start a daemon within %.0f s: %s" id
           session_start_s log)

let session_port (o : options) ~console_id =
  let* c = Console_config.resolve ?path:o.config console_id in
  let* key = Claim.key_of_console c.id in
  match Claim.read ~root:(Claim.default_root ()) key with
  | Claim.Held { holder = { kind = R.Session; daemon = Some d; _ }; _ } ->
      Ok (Some d.port)
  | Claim.Free | Claim.Held _ | Claim.Held_unread _ -> Ok None

(* [console watch]: the console's session, started detached when none is up
   (docs/design/Console-Watch-Session.md, phase 1); [flags] are the command's
   own, passed on to the session. *)
let watch_detached (o : options) ~console_id ~flags =
  let* c = Console_config.resolve ?path:o.config console_id in
  let* key = Claim.key_of_console c.id in
  let root = Claim.default_root () in
  match Claim.read ~root key with
  | Claim.Free -> start_session o ~root ~key c flags
  | Claim.Held { holder = { kind = R.Session; _ } as h; _ } ->
      print_session o c h;
      Ok 0
  | Claim.Held { holder; _ } -> Ok (held_by key holder)
  | Claim.Held_unread e -> Ok (Console_hold.busy_exit e)
