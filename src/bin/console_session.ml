(* Shared manual console daemon session for [gamepilot console watch|park|resume]
   and [gamepilot ctl --console ID]: starts a daemon for a configured console
   using its configured [watch_port] and registers it in the watch hub registry
   ([--registry <runs_dir>/.watch]) so manual sessions appear on the watch page
   and hub with zero extra flags. *)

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

let backend_of_console (c : Console_config.console) =
  match c.backend with
  | Switch { serial; capture } ->
      Daemon_process.Switch { serial; frames = Daemon_process.Capture capture }
  | Mgba { port } -> Daemon_process.Mgba { port }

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
let on_console (o : options) ~console_id ~kind ~id body =
  let* c = Console_config.resolve ?path:o.config console_id in
  Result.join
    (Console_hold.with_target ~consoles:[ c ] (backend_of_console c) ~kind
       ~id:(Console_hold.run_id id)
       ~busy:(fun e -> Ok (Console_hold.busy_exit e))
       (body c))

let temp_log_dir (o : options) =
  Option.value o.log_dir ~default:(Filename.get_temp_dir_name ())

(* The folder is the checkpoint's on this console: parks on two consoles at
   once keep apart. *)
let with_console (o : options) ~console_id ~checkpoint body =
  let run (c : Console_config.console) target =
    let dir =
      Daemon_process.session_folder ~log_dir:(temp_log_dir o)
        (checkpoint ^ "-" ^ c.id)
    in
    let* d = start_for_console o ~checkpoint ~dir c target in
    Fun.protect ~finally:(fun () -> Daemon_process.stop d) (fun () -> body d)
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
  Daemon_process.wait d;
  Ok 0

let watch_console (o : options) ~console_id =
  on_console o ~console_id ~kind:Console_claim.Claim_record.Session ~id:"manual"
    (run_watch o)
