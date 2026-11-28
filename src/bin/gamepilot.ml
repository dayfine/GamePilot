(* gamepilot run <program>|DIR/PLANS|--plan-dir DIR [flags]: a chain of
     checkpoints (Checkpoint_families)
   gamepilot run --plan PLAN.json [flags]: one checkpoint (Checkpoint_families)
   gamepilot replay checkpoint WIRELOG PLAN [flags]
   gamepilot programs (Programs_command)
   gamepilot guide PROGRAM | --write | --check (Guide_command)
   gamepilot status [--port N] (Status_command)
   gamepilot ctl [--port N] [--owner LABEL] COMMAND | run FILE (Ctl_command)
   gamepilot runs [--runs-dir DIR] (Runs_command)
   gamepilot switch-devices [--profile DIR] (Switch_devices)
   gamepilot bring-up [--serial PORT] (--capture DEVICE | --replay VIDEO)
     (Bring_up_command)
   gamepilot console park|resume [--serial PORT] (--capture DEVICE | --replay
     VIDEO) (Console_park_command)

   <program> (or --program) takes a registry id (Program_registry):
   <game>.<program>, or the program part alone while no other game has one. The
   old gamepilot checkpoints and gamepilot checkpoint still work: each prints
   its gamepilot run form on stderr, then runs it (Run_args). *)

let run_help =
  "Start and stop a Switch run\n\
  \  gamepilot programs\n\
  \  gamepilot guide PROGRAM\n\
  \  gamepilot switch-devices\n\
  \  gamepilot run PROGRAM --console ID\n\
  \  gamepilot run PROGRAM --backend switch --serial PORT --capture DEVICE \\\n\
  \      --from ID --to ID --mode testing\n\
  \  Live Switch runs serve a watch page by default. Use --no-watch to disable \
   it.\n\
  \  Stop with Ctrl-C, the watch page, or gamepilot stop RUN_ID.\n\
  \  Add --detach to launch in the background. Use gamepilot runs to find it.\n\
  \  Add --keepawake 0 to launch with idle controller nudges disabled.\n\
  \  Use gamepilot console keepawake off --watch-port N on a running watched \
   daemon.\n"

let console_help =
  Console_park_command.usage
  ^ "  Use Keep Awake on the watch page or gamepilot console keepawake off to \
     disable idle nudges.\n\
    \  Stop Run releases the controls and ends the active program.\n\
    \  Stop Console Session or Ctrl-C ends a standalone console watch.\n\
    \  For a raw gamepilot_daemon, use Ctrl-C or kill -TERM PID.\n\
    \  Add --watch-port N when launching gamepilot_daemon to serve a watch page.\n\
    \  gamepilot ctl --port N status    Check whether a daemon has an input \
     lease.\n"

let usage =
  "usage:\n" ^ Checkpoint_families.run_usage ^ Checkpoint_families.usage
  ^ "  (gamepilot checkpoints and gamepilot checkpoint: old forms of gamepilot \
     run)\n" ^ Programs_command.usage ^ Guide_command.usage
  ^ Status_command.usage ^ Ctl_command.usage ^ Runs_command.usage
  ^ Run_launch.usage ^ Switch_devices.usage ^ Bring_up_command.usage
  ^ Console_park_command.usage ^ Setup_command.usage ^ Ui_command.usage
  ^ "  gamepilot --version\n" ^ "\n" ^ run_help
  ^ "  See gamepilot console --help for console controls and stopping a \
     standalone keep-awake daemon.\n"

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

let run_registered id flags =
  Result.bind (Programs_command.plan_dir id) (fun dir ->
      Checkpoint_families.main dir flags)

let run_target target flags =
  match target with
  | Run_args.Program id -> run_registered id flags
  | Plan_folder dir -> Checkpoint_families.main dir flags
  | Plan plan -> Checkpoint_families.checkpoint plan flags

let run args = Run_launch.run run_target args

(* gamepilot checkpoints and gamepilot checkpoint: their gamepilot run form on
   stderr, then that run. *)
let old_command command parsed =
  exit_with
    (Result.bind parsed (fun args ->
         prerr_endline (Run_args.old_command_notice command args);
         run args))

let () =
  match List.tl (Array.to_list Sys.argv) with
  | [ "--version" ] ->
      print_endline (version_string ());
      exit 0
  | [ ("--help" | "-h") ] ->
      print_string usage;
      exit 0
  | [ "console"; ("--help" | "-h") ] ->
      print_string console_help;
      exit 0
  | "run" :: args when List.mem "--help" args || args = [ "-h" ] ->
      print_string
        (run_help ^ "\n" ^ Checkpoint_families.run_usage
       ^ Checkpoint_families.usage);
      exit 0
  | "run" :: args -> exit_with (Result.bind (Run_args.parse args) run)
  | "run-detached" :: id :: args ->
      exit_with
        (Result.bind (Run_args.parse args) (Run_launch.detached run_target ~id))
  | "stop" :: args -> exit_with (Run_launch.stop args)
  | (("checkpoints" | "checkpoint") as command) :: args -> (
      match Run_args.of_old_command command args with
      | Run parsed -> old_command command (Ok parsed)
      | Invalid_old_args e -> old_command command (Error e)
      | Not_old_command -> die usage)
  | "status" :: flags -> exit_with (Status_command.main flags)
  | "ctl" :: args -> exit_with (Ctl_command.main args)
  | "runs" :: flags -> exit_with (Runs_command.main flags)
  | "switch-devices" :: flags -> exit_with (Switch_devices.main flags)
  | "bring-up" :: flags -> exit_with (Bring_up_command.main flags)
  | "console" :: args -> exit_with (Console_park_command.main args)
  | "setup" :: args -> exit_with (Setup_command.main_setup args)
  | "doctor" :: args -> exit_with (Setup_command.main_doctor args)
  | "ui" :: args -> exit_with (Ui_command.main args)
  | "programs" :: flags -> exit_with (Programs_command.main flags)
  | "guide" :: args -> exit_with (Guide_command.main args)
  | "replay" :: "checkpoint" :: wirelog :: plan :: flags ->
      exit_with (Checkpoint_families.replay_checkpoint wirelog plan flags)
  | _ -> die usage
