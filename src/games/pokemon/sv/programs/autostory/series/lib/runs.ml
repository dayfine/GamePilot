open Live_run
open Engine_series
module Trials = Engine_run.Checkpoint_trials
module Series = Sv_series.Checkpoint_series
module Story = Sv_autostory.Story_checkpoint
module New_game_event = Sv_autostory.New_game_event
module Live_new_game = Sv_autostory.Live_new_game
module Live_settings = Sv_autostory.Live_change_settings
module Live_map_tutorial = Sv_autostory.Live_map_tutorial
module Live_pick_starter = Sv_autostory.Live_pick_starter
module Live_walk_and_talk = Sv_walk_live.Live_walk_and_talk

let ( let* ) = Result.bind
let load_title = Series.load_title

(* The new game's checkpoint launches the game from HOME; for the rest the
   running game's check enters the open game from there. *)
let start_screen = Switch.Initial_screen.In_game_or_home

let attempt_of = function
  | Ok () -> Trials.Attempt_passed
  | Error (f : Daemon_run.failed) ->
      Trials.Attempt_failed
        { at = f.at; reason = f.reason; repeats = f.repeats }

let play_new_game (inputs : Sv_inputs.t) ~log ~(backend : Wire.backend) choices
    =
  match List.assoc_opt choices inputs.new_game with
  | Some templates ->
      Live_new_game.run ~picture:backend.viewport ~log templates choices
  | None ->
      Error
        (Engine_run.Failure.cause ~repeats:true "bad_args"
           "new_game: its choices were not checked before the run")

(* A checkpoint of {!Sv_walk.Walk_and_talk}'s events holds their probes
   from the first to the last. *)
let holding_walk_probes (inputs : Sv_inputs.t) checkpoint
    ~(backend : Wire.backend) play =
  if Story.walks_and_talks checkpoint then
    Live_walk_and_talk.holding_probes ~picture:backend.viewport inputs.overworld
      play
  else play ()

(* A series runs on the console. *)
let delays = Sv_motion.Loop_delays.on_console

let walk_and_talk (inputs : Sv_inputs.t) ~memory ~reader ~legs ~listeners ~log
    ~(backend : Wire.backend) =
  let with_way =
    Sv_walk_live.Live_place_route.with_way ~delays ~picture:backend.viewport
      ~reader ~legs ~routes:inputs.place_routes ~log
  in
  Live_walk_and_talk.run ~memory ~listeners ~with_way ~delays
    ~picture:backend.viewport ~log inputs.overworld

let run_checkpoint ~mode (inputs : Sv_inputs.t) ~save_end checkpoint ~log
    ~backend report =
  let memory = Live_walk_and_talk.memory () in
  let run ~on_event =
    holding_walk_probes inputs checkpoint ~backend @@ fun () ->
    Sv_walk_live.Place_reader.holding ~delays ~picture:backend.viewport ~log
      (inputs.place_maps checkpoint.checkpoint_id)
    @@ fun reader ->
    Sv_walk_live.Live_place_log.beside reader ~log @@ fun listeners ->
    let legs =
      Sv_walk_live.Leg_log.make ~picture:backend.viewport
        ~readers:[ (module Sv_walk_live.Huts_ahead) ]
        ~log
    in
    let listeners =
      if Option.is_none reader then listeners
      else listeners @ [ Sv_walk_live.Leg_log.listener legs ]
    in
    Story.run ~on_event ~save_end ~log ~backend ~l_stick_png:inputs.l_stick_png
      ~options:inputs.options
      ~new_game:(play_new_game inputs ~log ~backend)
      ~change_settings:(fun () ->
        Live_settings.run ~picture:backend.viewport ~log inputs.settings)
      ~map_tutorial:(fun () ->
        Live_map_tutorial.run ~picture:backend.viewport ~log inputs.map_tutorial)
      ~pick_starter:(fun () ->
        Live_pick_starter.run ~picture:backend.viewport ~log inputs.overworld
          inputs.starter)
      ~rescue_legendary:
        (Sv_autostory.Live_rescue_legendary.run ~picture:backend.viewport ~log)
      ~walk_and_talk:
        (walk_and_talk inputs ~memory ~reader ~legs ~listeners ~log ~backend)
      ~save:
        (Live_walk_and_talk.end_save ~delays ~picture:backend.viewport ~log
           inputs.overworld)
      checkpoint
  in
  Series.of_engine_result
    (Sv_engine.Plan_watch.run ~mode:(Trials.mode_to_string mode) report run)

let watch_run_of (progress : Series_runner.progress) = function
  | None -> progress None
  | Some true -> progress (Some Trials.Passed)
  | Some false -> progress (Some (Trials.Failed { at = ""; repeats = false }))

let run_trial ~mode ~policy ~save_after_pass ~retries_override ~runs_dir daemons
    inputs (plan : Sv_engine.Plan.t) (trial : Series_chain.trial) ~progress =
  let checkpoint = plan.checkpoint in
  let retries = Option.value retries_override ~default:plan.retries in
  let save_end = Series_chain.should_save_end ~policy ~save_after_pass trial in
  let reload = Switch_series.reload_game_save Sv_actions.Live_enter_save.run in
  let watch_run = watch_run_of progress in
  (* 00.00-new-game launches the run's game by its title itself. *)
  let check_game =
    if New_game_event.starts_from_home checkpoint then None
    else
      Some
        (Running_game_check.check ~game:inputs.Sv_inputs.game
           ~home_arts:inputs.home_arts)
  in
  let one attempt =
    let reload_save =
      if Series_chain.needs_reload trial ~attempt then Some reload else None
    in
    Switch_series.run_attempt ~daemons ~runs_dir
      ~checkpoint_id:checkpoint.checkpoint_id
      ~mode:(Trials.mode_to_string mode)
      ~n:trial.number ~attempt
      ~already_at_start:(Series_chain.trial_already_at_start trial ~attempt)
      ~expectation:start_screen ?check_game ?reload_save
      ~create_report:(fun () ->
        Sv_engine.Plan_watch.create ~watch_run checkpoint)
      ~failed:Series.failed ~result_of:Series.result_of
      (run_checkpoint ~mode inputs ~save_end checkpoint)
  in
  let verdict, _ = Series_chain.run_attempts ~retries ~attempt_of one in
  Ok
    (match verdict with
    | Trials.Run_passed -> Ok ()
    | Trials.Run_failed { at; repeats; why } ->
        Series.failed ~repeats ~at ~reason:why
    | Trials.Attempt_again ->
        Series.failed ~repeats:true ~at:"retry"
          ~reason:"retries loop ended early")

let run_plans ~mode ~save_after_pass ~retries_override ~runs_dir ~policy inputs
    plans daemons =
  let hooks : _ Series_runner.hooks =
    {
      entry_id = (fun (p : Sv_engine.Plan.t) -> p.checkpoint.checkpoint_id);
      prepare = (fun p ~next:_ -> Ok p);
      run_trial =
        run_trial ~mode ~policy ~save_after_pass ~retries_override ~runs_dir
          daemons inputs;
      trial_of = Series.trial_of;
      verdict_note = (fun _ -> "");
      on_pass = (fun _ ~next:_ _ -> ());
    }
  in
  Series_runner.run ~mode ~policy ~now_ms:Run_record.now_ms ~log:print_endline
    hooks plans

let check_opening_reloads ~mode ~policy ~retries_override
    (plans : Sv_engine.Plan.t list) =
  let has_opening =
    List.exists
      (fun (p : Sv_engine.Plan.t) ->
        New_game_event.starts_from_home p.checkpoint)
      plans
  in
  let any_retry =
    List.exists
      (fun (p : Sv_engine.Plan.t) ->
        Option.value retries_override ~default:p.retries > 0)
      plans
  in
  if
    has_opening
    && (mode = Trials.Verification || policy.Trials.runs > 1 || any_retry)
  then
    Error
      "SV opening precedes the first save: verification, multiple runs, and \
       retries require a saved checkpoint"
  else Ok ()

(* The whole folder, for Ability_gate's run order; the selected ones kept. *)
let load_selected ~plan_dir (range : Plan_folder.selection) =
  let* all = Plan_folder.load_all ~load:Series.load_plan ~plan_dir range.all in
  let selected (p : Sv_engine.Plan.t) =
    List.mem p.checkpoint.checkpoint_id range.selected
  in
  let* () = Ability_gate.check all in
  let* () = Sv_autostory.Screen_flags.check all in
  Ok (List.filter selected all)

let run_series ~program ~options ~viewport plan_dir (f : unit Run_flags.flags) =
  let* mode = Run_flags.require_whole_checkpoint ~game:"SV" f in
  let* policy = Trials.policy ?runs:f.runs mode in
  let* viewport = viewport in
  let* range =
    Plan_folder.select_optional_range ~plan_dir ~from_id:f.from_id
      ~to_id:f.to_id
  in
  let* plans = load_selected ~plan_dir range in
  let* () =
    check_opening_reloads ~mode ~policy ~retries_override:f.retries plans
  in
  let* backend = Run_flags.daemon_backend f mode in
  let* () = Run_flags.require_switch ~game:"SV" backend in
  let* inputs = Sv_inputs.read ~options plans in
  let info =
    Run_flags.run_info ~program ~options ~from_id:range.from_id
      ~to_id:range.to_id f
  in
  Ok
    (Switch_series.run_series ~daemon:f.daemon ~runs_dir:f.runs_dir ~backend
       ~viewport ~daemon_flags:f.daemon_flags ~port:f.port ~watch:f.watch
       ~close_game:f.close_game
       ~mode:(Trials.mode_to_string mode)
       ~info ~checkpoints:range.selected
       (run_plans ~mode ~save_after_pass:f.save_after_pass
          ~retries_override:f.retries ~runs_dir:f.runs_dir ~policy inputs plans))

let replay_body ~reload ~save_end inputs checkpoint ~log
    ~(backend : Wire.backend) report =
  let run () =
    run_checkpoint ~mode:Trials.Testing inputs ~save_end checkpoint ~log
      ~backend report
  in
  if not reload then run ()
  else
    match
      Switch_series.reload_game_save Sv_actions.Live_enter_save.run ~log
        ~picture:backend.viewport
    with
    | Ok () -> run ()
    | Error reason -> Series.failed ~repeats:true ~at:"reload" ~reason

(* A live first attempt checks on HOME that the run's game runs, after the
   initial screen and unless it reloads (Switch_series.step_before). *)
let replay_check_game ~check_game ~reload inputs checkpoint ~log ~picture =
  if
    check_game && (not reload)
    && not (New_game_event.starts_from_home checkpoint)
  then
    Running_game_check.check ~game:inputs.Sv_inputs.game
      ~home_arts:inputs.home_arts ~log ~picture
  else Ok ()

let checked_replay_body ~reload ~save_end ~check_game inputs checkpoint ~log
    ~(backend : Wire.backend) report =
  match
    replay_check_game ~check_game ~reload inputs checkpoint ~log
      ~picture:backend.viewport
  with
  | Error reason -> Series.failed ~repeats:true ~at:"start" ~reason
  | Ok () ->
      replay_body ~reload ~save_end inputs checkpoint ~log ~backend report

let replay_attempt ~reload ~save_end ~check_game ~dir inputs checkpoint
    (backend : Wire.backend) =
  let log = Watch_report.log print_endline in
  let report = Sv_engine.Plan_watch.create checkpoint in
  let result =
    match
      Switch.Initial_screen.check ~log ~picture:backend.viewport start_screen
    with
    | Error reason -> Series.failed ~repeats:true ~at:"start" ~reason
    | Ok () ->
        checked_replay_body ~reload ~save_end ~check_game inputs checkpoint ~log
          ~backend report
  in
  match result with
  | Ok () -> Ok 0
  | Error failure ->
      Daemon_run.save_failure ~log
        Run_record.{ dir; name = Filename.basename dir }
        ~save_states:false;
      log (failure.at ^ ": " ^ failure.reason);
      Ok 1

let replay_decls =
  Sv_actions.New_game_choices.decls
  @ [ Sv_actions.Game_choice.decl; Sv_actions.Starter_choice.decl ]

let replay ?(reload = false) ?(save_end = false) ?(check_game = false)
    ?new_probes ?new_templates wirelog file args =
  let* pairs =
    Engine_expand.Table_decode.all_ok (List.map Run_options.pair args)
  in
  let* options = Run_options.check replay_decls pairs in
  let* plan = Series.read_plan file in
  let* log = Replay.log_of_file wirelog in
  let* inputs = Sv_inputs.read ~options [ plan ] in
  Replay.check_with_backend ?new_probes ?new_templates log
    (replay_attempt ~reload ~save_end ~check_game
       ~dir:(Filename.dirname wirelog) inputs plan.checkpoint)
