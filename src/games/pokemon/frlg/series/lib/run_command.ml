(* gamepilot run PROGRAM|DIR/PLANS --from ID --to ID --mode testing|verification
     [--runs N] [--states DIR] [--runs-dir DIR] [--daemon PATH]
     [--mgba-port N] [--port N] [--party SPECIES,...] [--center TOWN] [--walk]
     [--end-check-only] [--grind-battles N] [--watch] [--watch-port N]
     [--listen ADDR] [--backend mgba|switch --serial PORT --capture DEVICE]

   The checkpoint dev loop. A program's checkpoints are its plan files
   (<ID>.plan.json in the plan folder, in name order; --program ID in its place:
   Programs_command); each runs from its start state (<states>/<ID>.start.ss),
   as many times as the mode's policy says (Engine_run.Checkpoint_trials), each run with its own daemon and run folder
   (Run_record). A run passes when every event passed and the player ends at
   the checkpoint's declared end (Checkpoint_end) and the plan's
   postconditions hold (Pokemon_engine.Postcondition_check). With --end-check-only each
   run checks its start state against the postconditions and runs no event. The loop goes to the
   next checkpoint only after this one passed; in verification mode the last
   passing run's end becomes the next checkpoint's start state.

   --grind-battles N (testing) ends each grind, passing, after N battles: the
   run's summary says "grind capped at N" and which postconditions it skipped,
   and its end is never saved as the next checkpoint's start.

   --watch serves the run's watch page (the daemon's, docs/design/Watch-Page.md)
   on a free port (--watch-port fixes it), the same for every run of the
   series, lists it in the watch registry ($GAMEPILOT_RUNS/.watch) and starts
   the hub (Watch_hub, 127.0.0.1:47901) if none runs. --listen 0.0.0.0 (or
   $GAMEPILOT_WATCH_LISTEN) opens both to the LAN; Stop then takes the series'
   token, which the URL printed for other devices carries. The program's port
   (--port) is a free one too unless given, so runs do not collide.

   A repeating checkpoint (its plan's metadata.repeat: 05-grind-mr-mime, the grind
   round) runs round after round, each one run with its attempts, each passing
   round saved (on the Switch in the game, on mGBA as the next round's start
   state), until its goal (repeat.until), read after each passing round,
   holds; then the series goes on. A round's failure soft-resets to the last
   round's save. --max-rounds N runs at most N rounds in place of the plan's
   repeat.max_rounds; with --grind-battles, reaching it passes.

   --options KEY=VALUE (one pair each, repeatable): the program's own choices,
   checked against its registry entry before anything runs
   (Program_registry.check_options), written in each run's run.json and the
   series record (the watch page's run header), and handed to its game actions
   (Frlg_actions.Checkpoint_game.config).

   --record/--no-record, --keepawake SECONDS: each run's daemon's (Watch-Page.md).
   --speed S (mGBA): the daemon steps the emulator S times as fast; waits and
   timeouts stay game time.
   --backend switch runs on the Switch (docs/switch-bring-up.md): the daemon
   drives the controller board on --serial and reads the capture card
   --capture (gamepilot switch-devices prints the lab's); --replay VIDEO
   alone, without --serial, is a dry run on the daemon's fake board. The
   game's own save is the start, so there are no start states and only --mode
   testing runs: before a cold start, retry, or later trial the runner
   soft-resets to the last save (skipping the reset when continuing directly
   from a passing checkpoint or round), then checks the start; a run that passes
   is saved in the game (--save-after-pass, the default; --no-save-after-pass),
   a failed one soft-resets back to the last save (Checkpoints_series.Console_runs,
   Console_session).

   Each run reads the party from the members' summaries before its first
   action that finds a member by its species, so a save whose other members
   differ keeps every slot right; --party only states the first checkpoint's
   party for the Switch's start check when no checkpoint before it promises
   one.

   --make-room MAP (the save's map) runs the generated checkpoint 00-make-room first
   when the chain needs party room (Make_room_command).

   --from-event ID|N [--to-event ID|N] (mGBA, testing, one checkpoint: --to
   is --from unless given) runs that checkpoint from the save state kept at
   the event's start (Pokemon_engine.Event_snapshot: every mGBA run keeps one at each
   event it reaches cleanly) to the given event or the last, the end checks
   only when it runs the last. Its mode is "from-event" (run.json's
   from_event and to_event): it never verifies the checkpoint nor saves its
   end as the next start. The Switch has no save states: refused there.

   --preflight --from ID reads, from the save, what checkpoint ID's plan needs
   and prints a table (Preflight_command), its own run; exit 1 on a mismatch.

   --states defaults to $GAMEPILOT_STATES and --runs-dir to $GAMEPILOT_RUNS,
   else to $HOME/.local/share/gamepilot/{states,runs}.

   Mirrors, on the fork's frlg/lean (SerialPrograms/Source/Pokemon/AutoStory/):
   the start and end checkpoint range (Options/Pokemon_StoryRangeOptions.h)
   and the engine's run over it (Engine/Pokemon_StoryEngine.cpp); the
   verification loop (Engine/Pokemon_StoryVerifyRuns.cpp) for the runs of one
   checkpoint; the program leaving the game where it failed
   (PokemonFRLG_AutoStory.cpp), here as failure.ss. Not ported yet: retries
   inside a run (a checkpoint's attempts with a reload between,
   Engine/Pokemon_StoryEngine.cpp), the reproduction phase, the overlay log. mGBA itself is
   started and closed around the command by run/run_checkpoints_on_mgba.sh. *)

open Engine_run
include Run_flags

(* What the registry says of the program (Run_command.mli). *)
type program = {
  fields : string -> (string * string) list;
  viewport : (string option, string) result;
  home_tile : Switch.Home_screen.tile_color option;
  options : Run_options.t;
}

let ( let* ) = Result.bind

(* What each run's run.json says of the series (or the pre-flight). *)
let run_info program plan_dir f kind ~from_id ~to_id =
  Run_flags.run_info ~kind ~program:(program.fields plan_dir) ~from_id ~to_id
    ~options:program.options f

let watch_of f =
  Watch_hub.for_runs_dir ~daemon:f.daemon ~runs_dir:f.runs_dir f.watch

(* The pre-flight's (and --make-room's party read's) setup. *)
let preflight_setup program plan_dir f target ~viewport ~from_id :
    Preflight_command.setup =
  let info = run_info program plan_dir f Preflight ~from_id ~to_id:from_id in
  let { states; runs_dir; daemon; _ } = f in
  {
    states;
    runs_dir;
    daemon;
    target;
    viewport;
    home_tile = program.home_tile;
    options = program.options;
    info;
    watch = watch_of f;
  }

(* --from-event: testing by default, one checkpoint (--to is --from unless
   given). *)
let mode_and_to f ~from_id =
  match f.from_event with
  | None ->
      let* to_id = required "--to" f.to_id in
      let* mode = required "--mode" f.mode in
      Ok (mode, to_id)
  | Some _ ->
      Ok
        ( Option.value f.mode ~default:Checkpoint_trials.Testing,
          Option.value f.to_id ~default:from_id )

(* A partial run's own rules (Engine_run.Event_range.check). *)
let check_from_event f mode ~checkpoints =
  match f.from_event with
  | None -> Ok ()
  | Some _ ->
      Event_range.check ~mode ~keeps_states:(f.backend = "mgba") ~checkpoints

let from_event f = Option.map (fun first -> (first, f.to_event)) f.from_event

(* The command's hold on the console: its claim, for the whole command
   (pre-flight, make-room and every checkpoint). *)
let on_console program plan_dir backend body =
  let label =
    Option.value
      (List.assoc_opt "program" (program.fields plan_dir))
      ~default:(Filename.basename plan_dir)
  in
  Result.join
    (Console_hold.with_target backend ~kind:Console_claim.Claim_record.Run
       ~id:(Console_hold.run_id label)
       ~busy:(fun e -> Ok (Console_hold.busy_exit e))
       body)

let range_plans ~plan_dir ~from_id ~to_id =
  let* range = Plan_dir.select_range ~plan_dir ~from_id ~to_id in
  List.fold_left
    (fun acc id ->
      let* plans = acc in
      let* plan = Plan_dir.load_plan ~plan_dir id in
      Ok (plan :: plans))
    (Ok []) range.selected

(* On the Switch, the configured console the series drives (the one on its
   controller board, whose claim it holds: Console_hold), which keys the RNG
   actions' calibration (Frlg_rng.Switch_rng_calibration). Refused here, before
   any button, when the board is no configured console and a checkpoint runs
   an RNG action. *)
let unknown_console ~plan_dir ~from_id ~to_id =
  let* plans = range_plans ~plan_dir ~from_id ~to_id in
  if List.exists Frlg_actions.Checkpoint_rng_actions.runs_rng plans then
    Error Frlg_actions.Checkpoint_rng_actions.no_console
  else Ok None

let switch_console ?consoles ~plan_dir ~from_id ~to_id backend =
  let* consoles =
    Option.fold ~none:(Console_config.load ()) ~some:Result.ok consoles
  in
  match Console_hold.console_id consoles backend with
  | Some _ as id -> Ok id
  | None -> unknown_console ~plan_dir ~from_id ~to_id

let console_id ?consoles ~plan_dir ~from_id ~to_id
    (backend : Daemon_process.backend) =
  match backend with
  | Mgba _ -> Ok None
  | Switch _ -> switch_console ?consoles ~plan_dir ~from_id ~to_id backend

(* A series' setup: its checkpoints on the watch page, its own daemons. *)
let live_setup program (f : Pokemon_flags.flags) ~info ~world ~backend ~target
    ~viewport ~console_id ~mode ~policy checkpoints : Live_checkpoint.setup =
  let series : Series_daemons.series =
    { info; mode = Checkpoint_trials.mode_to_string mode; checkpoints }
  in
  {
    states = f.states;
    runs_dir = f.runs_dir;
    backend;
    common = { f.game.common with port = f.port };
    mode;
    policy;
    world;
    info;
    program_options = program.options;
    daemons =
      Series_daemons.create_for_runs ~daemon:f.daemon ~runs_dir:f.runs_dir
        ~target ~viewport ~daemon_flags:f.daemon_flags ~port:f.port
        ~watch:f.watch series;
    save_after_pass = f.save_after_pass;
    close_game = f.close_game;
    home_tile = program.home_tile;
    max_rounds = f.max_rounds;
    from_event = from_event f;
    console_id;
  }

(* The save a census is of (Census_cache). *)
let census_save (f : Pokemon_flags.flags) ~console_id ~from_id
    (backend : Daemon_process.backend) : Census_cache.save =
  match (backend, console_id) with
  | Switch _, Some id -> Console id
  | Switch _, None -> Console "switch"
  | Mgba _, _ -> Mgba_state (Filename.concat f.states (from_id ^ ".start.ss"))

let series_on program plan_dir (f : Pokemon_flags.flags) ~mode ~from_id ~to_id
    ~viewport ~console_id backend target =
  let* plan_dir, from_id =
    Make_room_command.with_room ~plan_dir ~from_id f.game.make_room
      (preflight_setup program plan_dir f target ~viewport ~from_id)
  in
  let* policy = Checkpoint_trials.policy ?runs:f.runs mode in
  let* range = Plan_dir.select_range ~plan_dir ~from_id ~to_id in
  let* world = Frlg_checkpoints.Checkpoint_run.load_world () in
  let info =
    run_info program plan_dir f Checkpoints ~from_id:range.from_id
      ~to_id:range.to_id
  in
  let setup_for =
    live_setup program f ~info ~world ~backend ~target ~viewport ~console_id
  in
  let* census_policy = Checkpoint_trials.policy Checkpoint_trials.Testing in
  let run_series ~plan_dir ids =
    let setup = setup_for ~mode:Testing ~policy:census_policy ids in
    Checkpoint_series.run ~plan_dir
      {
        setup with
        save_after_pass = false;
        close_game = false;
        from_event = None;
      }
      ids ~after:None
  in
  let* selected =
    Census_command.filter ~plan_dir ~options:program.options
      ~runs_dir:f.runs_dir ~run_series
      (census_save f ~console_id ~from_id:range.from_id backend)
      range.selected
  in
  let* () = check_from_event f mode ~checkpoints:(List.length selected) in
  Ok
    (Checkpoint_series.run ~plan_dir
       (setup_for ~mode ~policy selected)
       selected ~after:range.after)

let run_series program plan_dir (f : Pokemon_flags.flags) =
  let* from_id = required "--from" f.from_id in
  let* mode, to_id = mode_and_to f ~from_id in
  let* () = check_from_event f mode ~checkpoints:1 in
  let* backend = daemon_backend f mode in
  let* console_id = console_id ~plan_dir ~from_id ~to_id backend in
  let* viewport = program.viewport in
  on_console program plan_dir backend
    (series_on program plan_dir f ~mode ~from_id ~to_id ~viewport ~console_id
       backend)

let preflight program plan_dir f =
  let* from_id = required "--from" f.from_id in
  let* backend = daemon_backend f Checkpoint_trials.Testing in
  let* viewport = program.viewport in
  on_console program plan_dir backend (fun target ->
      Preflight_command.run ~plan_dir ~from_id
        (preflight_setup program plan_dir f target ~viewport ~from_id))

(* A program over the Pokémon grid rules (Checkpoint_families): its
   preflight, or its series. *)
let run_grid ~program plan_dir f =
  if f.preflight then preflight program plan_dir f
  else run_series program plan_dir f
