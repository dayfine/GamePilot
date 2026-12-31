(* gamepilot run PROGRAM|DIR/PLANS --from ID --to ID --mode testing|verification

   The checkpoint dev loop (docs/design/Engine-Boundary.md): each checkpoint
   runs from its start state in its own daemon and run folder (Run_record),
   verifying Checkpoint_end and its postconditions.
   Mirrors, on the fork's frlg/lean (SerialPrograms/Source/Pokemon/AutoStory/):
   Options/Pokemon_StoryRangeOptions.h, Engine/Pokemon_StoryEngine.cpp,
   Engine/Pokemon_StoryVerifyRuns.cpp, and PokemonFRLG_AutoStory.cpp. *)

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
let preflight_setup program plan_dir (f : Pokemon_flags.flags) target ~viewport
    ~from_id ~console_id : Preflight_command.setup =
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
    party_save = Option.map (fun id -> Census_cache.Console id) console_id;
    full_party_read = f.game.full_party_read;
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

let range_plans ~route ~plan_dir ~from_id ~to_id =
  let* range = Plan_dir.select_range_for ~route ~plan_dir ~from_id ~to_id in
  List.fold_left
    (fun acc id ->
      let* plans = acc in
      let* plan = Plan_dir.load_plan ?route ~plan_dir id in
      Ok (plan :: plans))
    (Ok []) range.selected

(* On the Switch, the configured console the series drives (the one on its
   controller board, whose claim it holds: Console_hold), which keys the RNG
   actions' calibration (Frlg_rng.Switch_rng_calibration). Refused here, before
   any button, when the board is no configured console and a checkpoint runs
   an RNG action. *)
let unknown_console ~route ~plan_dir ~from_id ~to_id =
  let* plans = range_plans ~route ~plan_dir ~from_id ~to_id in
  if List.exists Frlg_actions.Checkpoint_rng_actions.runs_rng plans then
    Error Frlg_actions.Checkpoint_rng_actions.no_console
  else Ok None

let switch_console ?consoles ?(route = None) ~plan_dir ~from_id ~to_id backend =
  let* consoles =
    Option.fold ~none:(Console_config.load ()) ~some:Result.ok consoles
  in
  match Console_hold.console_id consoles backend with
  | Some _ as id -> Ok id
  | None -> unknown_console ~route ~plan_dir ~from_id ~to_id

let console_id_for ?consoles ~route ~plan_dir ~from_id ~to_id
    (backend : Daemon_process.backend) =
  match backend with
  | Mgba _ -> Ok None
  | Switch _ ->
      switch_console ?consoles ~route ~plan_dir ~from_id ~to_id backend

let console_id ?consoles ~plan_dir ~from_id ~to_id backend =
  console_id_for ?consoles ~route:None ~plan_dir ~from_id ~to_id backend

(* An Unown letter a chamber of the range does not have, before any button. *)
let check_letter ?(route = None)
    ?(log = fun line -> print_endline ("[Checkpoints] " ^ line)) ~options
    ~plan_dir ~from_id ~to_id () =
  Frlg_actions.Unown_hunt.check_plans ~log ~options (fun () ->
      range_plans ~route ~plan_dir ~from_id ~to_id)

let live_setup program (f : Pokemon_flags.flags) ~info ~world ~backend ~target
    ~viewport ~console_id ~mode ~policy checkpoints : Live_checkpoint.setup =
  let series : Series_daemons.series =
    { info; mode = Checkpoint_trials.mode_to_string mode; checkpoints }
  in
  let daemons =
    Series_daemons.create_for_runs ~daemon:f.daemon ~runs_dir:f.runs_dir ~target
      ~viewport ~daemon_flags:f.daemon_flags ~port:f.port ~watch:f.watch series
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
    daemons;
    save_after_pass = f.save_after_pass;
    close_game = f.close_game;
    home_tile = program.home_tile;
    retries = f.retries;
    max_rounds = f.max_rounds;
    from_event = from_event f;
    console_id;
  }

let run_census ~setup_for ~policy ~plan_dir ids =
  let setup = setup_for ~mode:Checkpoint_trials.Testing ~policy ids in
  let passed = ref None in
  let code =
    Checkpoint_series.run
      ~passed:(fun r -> passed := Some r)
      ~plan_dir
      {
        setup with
        save_after_pass = false;
        close_game = false;
        retries = None;
        from_event = None;
      }
      ids ~after:None
  in
  if code = 0 then !passed else None

let dispatch_series ~program ~plan_dir ~f ~mode ~policy ~setup_for ~run_series
    ~save (range : Plan_dir.selection) =
  if Living_dex_command.is_living_dex program.options then
    let run_batch ~plan_dir ids =
      Checkpoint_series.run ~plan_dir
        (setup_for ~mode ~policy ids)
        ids ~after:None
    in
    Living_dex_command.run ~options:program.options ~run_census:run_series
      ~run_batch save
  else
    let* chain =
      Census_command.filter ~plan_dir ~options:program.options ~run_series save
        range.selected
    in
    let selected = List.map fst chain in
    let* () = check_from_event f mode ~checkpoints:(List.length selected) in
    Ok
      (Checkpoint_series.run ~options:(List.map snd chain) ~plan_dir
         (setup_for ~mode ~policy selected)
         selected ~after:range.after)

let series_on program plan_dir (f : Pokemon_flags.flags) ~mode ~from_id ~to_id
    ~viewport ~console_id backend target =
  let route = Plan_dir.route_of_options ~plan_dir program.options in
  let* plan_dir, from_id =
    Make_room_command.with_room ?route ~plan_dir ~from_id ~to_id
      f.game.make_room
      (preflight_setup program plan_dir f target ~viewport ~from_id ~console_id)
  in
  let* policy = Checkpoint_trials.policy ?runs:f.runs mode in
  let route = Plan_dir.route_of_options ~plan_dir program.options in
  let* range = Plan_dir.select_range_for ~route ~plan_dir ~from_id ~to_id in
  let* world = Frlg_checkpoints.Checkpoint_run.load_world () in
  let info =
    run_info program plan_dir f Checkpoints ~from_id:range.from_id
      ~to_id:range.to_id
  in
  let setup_for =
    live_setup program f ~info ~world ~backend ~target ~viewport ~console_id
  in
  let* census_policy = Checkpoint_trials.policy Checkpoint_trials.Testing in
  let run_series = run_census ~setup_for ~policy:census_policy in
  let save =
    Census_command.save ~states:f.states ~console_id ~from_id:range.from_id
      backend
  in
  dispatch_series ~program ~plan_dir ~f ~mode ~policy ~setup_for ~run_series
    ~save range

let run_series program plan_dir (f : Pokemon_flags.flags) =
  let* from_id = required "--from" f.from_id in
  let* mode, to_id = mode_and_to f ~from_id in
  let* () = check_from_event f mode ~checkpoints:1 in
  let* backend = daemon_backend f mode in
  let route = Plan_dir.route_of_options ~plan_dir program.options in
  let* () =
    check_letter ~route ~options:program.options ~plan_dir ~from_id ~to_id ()
  in
  let* console_id = console_id_for ~route ~plan_dir ~from_id ~to_id backend in
  let* viewport = program.viewport in
  on_console program plan_dir backend
    (series_on program plan_dir f ~mode ~from_id ~to_id ~viewport ~console_id
       backend)

let preflight program plan_dir f =
  let* from_id = required "--from" f.from_id in
  let route = Plan_dir.route_of_options ~plan_dir program.options in
  let* () =
    check_letter ~route ~options:program.options ~plan_dir ~from_id
      ~to_id:(Option.value f.to_id ~default:from_id)
      ()
  in
  let* backend = daemon_backend f Checkpoint_trials.Testing in
  let* viewport = program.viewport in
  (* No configured console: nothing kept, every member read. *)
  let console_id =
    Result.value ~default:None
      (console_id_for ~route ~plan_dir ~from_id ~to_id:from_id backend)
  in
  on_console program plan_dir backend (fun target ->
      Preflight_command.run ?route ~plan_dir ~from_id ?to_id:f.to_id
        (preflight_setup program plan_dir f target ~viewport ~from_id
           ~console_id))

(* A program over the Pokémon grid rules (Checkpoint_families): its
   preflight, or its series. *)
let run_grid ~program plan_dir f =
  if f.preflight then preflight program plan_dir f
  else run_series program plan_dir f
