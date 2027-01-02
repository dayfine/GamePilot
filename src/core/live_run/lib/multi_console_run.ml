(* Multi-console runtime: unified run folder, per-slot daemons, and shared
   cancellation (Multi_console_run.mli). *)

let ( let* ) = Result.bind

type slot_paths = {
  slot : string;
  dir : string;
  wire_log : string;
  out_file : string;
}

type folder = { dir : string; coord_log : string; slots : slot_paths list }

type slot_config = {
  slot : string;
  role : string;
  target : Daemon_process.target;
  viewport : string option;
  daemon_flags : string list;
  watch : Daemon_process.watch option;
  options : (string * string) list;
}

let make_slot_config ?viewport ?(daemon_flags = []) ?watch ?(options = []) ~slot
    ~role ~target () =
  { slot; role; target; viewport; daemon_flags; watch; options }

type slot_daemon = {
  config : slot_config;
  paths : slot_paths;
  daemon : Daemon_process.t;
}

type 'a runner_steps = {
  start_daemon :
    slot:slot_config -> paths:slot_paths -> (Daemon_process.t, string) result;
  stop_daemon : Daemon_process.t -> unit;
  run_session :
    scope:Multi_console.Scope.t ->
    slot:slot_daemon ->
    (unit -> ('a, string) result) ->
    ('a, string) result;
}

type context = {
  folder : folder;
  scope : Multi_console.Scope.t;
  coord_log : Multi_console.Coord_log.recorder;
  daemons : slot_daemon list;
}

let validate_slots slots =
  if slots = [] then Error "multi-console run requires at least one slot"
  else
    let rec go seen = function
      | [] -> Ok ()
      | s :: _ when String.trim s = "" -> Error "slot name cannot be empty"
      | s :: _ when List.mem s seen ->
          Error (Printf.sprintf "duplicate slot name %s" s)
      | s :: rest -> go (s :: seen) rest
    in
    go [] slots

let make_slot_paths ~slots_root slot =
  let dir = Filename.concat slots_root slot in
  Run_record.make_dirs dir;
  {
    slot;
    dir;
    wire_log = Filename.concat dir "wire.jsonl";
    out_file = Filename.concat dir "daemon.log";
  }

let prepare_folder ~dir ~slots =
  let* () = validate_slots slots in
  Run_record.make_dirs dir;
  let slots_root = Filename.concat dir "slots" in
  let slot_paths = List.map (make_slot_paths ~slots_root) slots in
  Ok { dir; coord_log = Filename.concat dir "coord.jsonl"; slots = slot_paths }

let attached_daemon ~out_file (session : Daemon_process.attached) :
    Daemon_process.t =
  {
    pid = 0;
    out_file;
    port = session.port;
    watch_port = session.watch_port;
    claim = None;
  }

let start_own_daemon ~daemon ~checkpoint ~slot ~paths =
  let backend = Daemon_process.target_backend slot.target in
  let flags =
    Daemon_process.viewport_args backend slot.viewport @ slot.daemon_flags
  in
  Daemon_process.start ?watch:slot.watch ~flags ~daemon ~target:slot.target
    ~port:0 ~wire_log:paths.wire_log ~out_file:paths.out_file ~checkpoint ()

let live_start_daemon ~daemon ~checkpoint ~slot ~paths =
  match Daemon_process.target_session slot.target with
  | Some session -> Ok (attached_daemon ~out_file:paths.out_file session)
  | None -> start_own_daemon ~daemon ~checkpoint ~slot ~paths

let live_stop_daemon (d : Daemon_process.t) =
  if d.pid > 0 then Daemon_process.stop d

let guarded_body body _backend =
  Daemon_run.guard_session
    ~on_stop:(fun reason -> Error ("stopped: " ^ reason))
    ~on_raised:(fun exn -> Error (Printexc.to_string exn))
    body

let run_on_slot ~checkpoint ~failed ~slot body =
  match Daemon_process.target_session slot.config.target with
  | Some session ->
      Daemon_run.run_attached ?viewport:slot.config.viewport
        ~record:Wire.Hello_run.No_record ~failed ~dir:slot.paths.dir ~checkpoint
        ~session (guarded_body body)
  | None ->
      Daemon_run.run_live ~failed ~dir:slot.paths.dir ~port:slot.daemon.port
        (guarded_body body)

let live_run_session ~checkpoint ~scope ~slot body =
  let requested () =
    Multi_console.Scope.stop_requested scope ()
    || Daemon_process.stop_asked slot.config.target
  in
  let request () =
    Multi_console.Scope.cancel scope ~target_slot:slot.config.slot
      ~reason:"stop requested"
  in
  let failed (f : Daemon_run.failed) = Error (f.at ^ ": " ^ f.reason) in
  Live.with_run_stop ~requested ~request (fun () ->
      run_on_slot ~checkpoint ~failed ~slot body)

let live_runner_steps ~daemon ~checkpoint () =
  {
    start_daemon = live_start_daemon ~daemon ~checkpoint;
    stop_daemon = live_stop_daemon;
    run_session = live_run_session ~checkpoint;
  }

let request_stop ctx ~reason =
  Multi_console.Scope.cancel ctx.scope ~reason;
  List.iter
    (fun sd -> Daemon_process.ask_stop sd.config.target ~owner:reason)
    ctx.daemons

let stop_all steps daemons_rev =
  List.iter (fun sd -> steps.stop_daemon sd.daemon) daemons_rev

let start_one steps started_rev (config, slot_paths) =
  match steps.start_daemon ~slot:config ~paths:slot_paths with
  | Ok daemon -> Ok ({ config; paths = slot_paths; daemon } :: started_rev)
  | Error e ->
      stop_all steps started_rev;
      Error (Printf.sprintf "slot %s daemon failed: %s" config.slot e)

let start_all steps configs paths =
  let step acc pair = Result.bind acc (fun rev -> start_one steps rev pair) in
  Result.map List.rev (List.fold_left step (Ok []) (List.combine configs paths))

let with_run ~steps ~dir ~slots body =
  let slot_names = List.map (fun s -> s.slot) slots in
  let* folder = prepare_folder ~dir ~slots:slot_names in
  let* coord_log = Multi_console.Coord_log.create_file folder.coord_log in
  let close_log () = ignore (Multi_console.Coord_log.close coord_log) in
  match start_all steps slots folder.slots with
  | Error e ->
      close_log ();
      Error e
  | Ok daemons ->
      let scope = Multi_console.Scope.create ~log:coord_log ~id:"run" () in
      let ctx = { folder; scope; coord_log; daemons } in
      Fun.protect
        ~finally:(fun () ->
          stop_all steps (List.rev daemons);
          close_log ())
        (fun () -> body ctx)

let find_daemon daemons slot_name =
  List.find_opt (fun sd -> sd.config.slot = slot_name) daemons

let run_slot ~steps daemons worker ~scope ~slot =
  match find_daemon daemons slot with
  | None -> Error (Printf.sprintf "unknown slot %s" slot)
  | Some slot_daemon ->
      steps.run_session ~scope ~slot:slot_daemon (fun () ->
          worker ~scope ~slot:slot_daemon)

let run_phase ~steps ctx ~policy worker =
  let slot_names = List.map (fun sd -> sd.config.slot) ctx.daemons in
  Multi_console.run_parallel ~parent:ctx.scope ~log:ctx.coord_log ~policy
    ~slots:slot_names
    (run_slot ~steps ctx.daemons worker)
