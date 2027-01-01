(* The gamepilot command: hands each subcommand (listed in [usage]) to its
   module. <program> (or --program) takes a registry id (Program_registry):
   <game>.<program>, or the program part alone while no other game has one.
   The old gamepilot checkpoints and gamepilot checkpoint still work: each
   prints its gamepilot run form on stderr, then runs it (Run_args). *)

let usage =
  "usage:\n" ^ Checkpoint_families.run_usage ^ Checkpoint_families.usage
  ^ "  (gamepilot checkpoints and gamepilot checkpoint: old forms of gamepilot \
     run)\n" ^ Sequence_command.usage ^ Queue_command.usage
  ^ Programs_command.usage ^ Guide_command.usage ^ Status_command.usage
  ^ Ctl_command.usage ^ Runs_command.usage ^ Runs_wait_command.usage
  ^ Home_dex_boxes_command.usage ^ Switch_devices.usage ^ Bring_up_command.usage
  ^ Console_park_command.usage ^ Console_status_command.usage
  ^ Console_access_command.usage ^ Console_keepawake_command.usage
  ^ Stop_command.usage ^ Setup_command.usage ^ Ui_command.usage
  ^ "  gamepilot --version\n"

let version_string () =
  let ver = if Version.version = "" then "dev" else Version.version in
  let sha = if Version.git_sha = "" then "unknown" else Version.git_sha in
  Printf.sprintf "gamepilot %s (%s)" ver sha

let die msg =
  prerr_string msg;
  exit 2

let exit_with = function
  | Ok code -> exit code
  | Error e -> die (e ^ "\n" ^ usage)

let check_multi_console id multi_flags =
  match Program_registry.find id with
  | None -> Ok ()
  | Some desc ->
      Run_args.Multi_console_flags.validate ~program:desc.id desc.consoles
        multi_flags

let run_registered id flags =
  let ( let* ) = Result.bind in
  let* multi_flags, remaining = Run_args.Multi_console_flags.parse flags in
  let* () = check_multi_console id multi_flags in
  if Multi_console_command.is_multi multi_flags then
    Multi_console_command.run id multi_flags remaining
  else
    let* dir = Programs_command.plan_dir id in
    Checkpoint_families.main dir remaining

let rec daemon_flag = function
  | "--daemon" :: path :: _ -> Some path
  | _ :: rest -> daemon_flag rest
  | [] -> None

let rec watch_port_flag = function
  | "--watch-port" :: v :: _ -> int_of_string_opt v
  | _ :: rest -> watch_port_flag rest
  | [] -> None

let run_target (args : Run_args.t) =
  let keep_session = List.mem "--keep-session" args.flags in
  let daemon = daemon_flag args.flags in
  let watch_port = watch_port_flag args.flags in
  Live_run.Console_hold.with_attach_options ?daemon ~keep_session ?watch_port
    (fun () ->
      let expanded f =
        Result.bind (Console_config.expand_console_flag args.flags) f
      in
      match args.target with
      | Program id -> expanded (run_registered id)
      | Plan_folder dir -> expanded (Checkpoint_families.main dir)
      | Plan plan -> Checkpoint_families.checkpoint plan args.flags
      | Sequence file -> expanded (Sequence_command.run_file file)
      | Resume_sequence id -> expanded (Sequence_command.resume id))

(* gamepilot run: what [args] name, expanding [--console ID] if given into the
   console's backend flags. One plan (--plan) attaches to a running daemon, so
   its --console only names the console (its Switch RNG calibration's key). An
   agent's run on a console first asks the scarce-run gate (Scarce_gate_verify). *)
let run (args : Run_args.t) =
  Scarce_gate_verify.guard_run args (fun () ->
      Disk_floor_guard.guard ~flags:args.flags (fun () -> run_target args))

(* gamepilot checkpoints and gamepilot checkpoint: their gamepilot run form on
   stderr, then that run. *)
let old_command command parsed =
  exit_with
    (Result.bind parsed (fun args ->
         prerr_endline (Run_args.old_command_notice command args);
         run args))

(* --override, for any command: lets a run or ctl use a console reserved for
   someone else (Console_access), and passes to detached children. *)
let args =
  let all = List.tl (Array.to_list Sys.argv) in
  if List.mem "--override" all then
    Unix.putenv Console_claim.Console_access.override_env "1";
  List.filter (( <> ) "--override") all

(* --runs-dir DIR, for any command: DIR is $GAMEPILOT_RUNS for this process
   and its children, so consoles' claims ($GAMEPILOT_RUNS/.consoles) are
   taken and read where the hub started with that folder reads them. *)
let rec runs_dir_flag = function
  | "--runs-dir" :: dir :: _ -> Some dir
  | _ :: rest -> runs_dir_flag rest
  | [] -> None

let () = Option.iter (Unix.putenv "GAMEPILOT_RUNS") (runs_dir_flag args)

let () =
  match args with
  | [ "--version" ] ->
      print_endline (version_string ());
      exit 0
  | "run" :: args when List.mem "--help" args ->
      print_string usage;
      exit 0
  | "run" :: args when List.mem Run_detach.flag args ->
      exit_with (Run_detach.main args)
  | "run" :: args -> exit_with (Result.bind (Run_args.parse args) run)
  | (("checkpoints" | "checkpoint") as command) :: args -> (
      match Run_args.of_old_command command args with
      | Run parsed -> old_command command (Ok parsed)
      | Invalid_old_args e -> old_command command (Error e)
      | Not_old_command -> die usage)
  | "status" :: flags -> exit_with (Status_command.main flags)
  | "ctl" :: args -> exit_with (Ctl_command.main args)
  | "runs" :: "wait" :: flags -> exit_with (Runs_wait_command.main flags)
  | "runs" :: flags -> exit_with (Runs_command.main flags)
  | "home-dex-boxes" :: args -> exit_with (Home_dex_boxes_command.main args)
  | "switch-devices" :: flags -> exit_with (Switch_devices.main flags)
  | "bring-up" :: flags -> exit_with (Bring_up_command.main flags)
  | "console" :: "status" :: flags ->
      exit_with (Console_status_command.main flags)
  | "console" :: (("off" | "on" | "reserve" | "release") as action) :: flags ->
      exit_with (Console_access_command.main action flags)
  | "console" :: "keepawake" :: args ->
      exit_with (Console_keepawake_command.main args)
  | "console" :: args -> exit_with (Console_park_command.main args)
  | "stop" :: flags -> exit_with (Stop_command.main flags)
  | "setup" :: args -> exit_with (Setup_command.main_setup args)
  | "doctor" :: args -> exit_with (Setup_command.main_doctor args)
  | "ui" :: args -> exit_with (Ui_command.main args)
  | "programs" :: flags -> exit_with (Programs_command.main flags)
  | "sequence" :: args -> exit_with (Sequence_command.main args)
  | "queue" :: args -> exit_with (Queue_command.main args)
  | "guide" :: args -> exit_with (Guide_command.main args)
  | "replay" :: "checkpoint" :: wirelog :: plan :: flags ->
      exit_with (Checkpoint_families.replay_checkpoint wirelog plan flags)
  | _ -> die usage
