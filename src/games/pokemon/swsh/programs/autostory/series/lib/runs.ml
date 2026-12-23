open Live_run
open Engine_series
module Trials = Engine_run.Checkpoint_trials
module Story = Swsh_autostory.Story_checkpoint
module Live_story = Swsh_autostory.Live_story

let ( let* ) = Result.bind

let read_plan file =
  let* plan = Swsh_engine.Plan_decode.load file in
  if plan.game = "swsh" then Ok plan
  else Error (file ^ ": expected a SwSh checkpoint")

let load_plan ~plan_dir id =
  let* plan = read_plan (Plan_folder.plan_file ~plan_dir id) in
  if plan.checkpoint.checkpoint_id = id then Ok plan
  else Error (id ^ ": checkpoint id differs from filename")

let load_title ~plan_dir id =
  let* plan = load_plan ~plan_dir id in
  Ok (id, plan.checkpoint.title)

let failed ~repeats ~at ~reason = Error Daemon_run.{ repeats; at; reason }

let result_of =
  Result.map_error (fun (f : Daemon_run.failed) -> (f.at, f.reason))

let trial_of = function
  | Ok () -> Trials.Passed
  | Error (f : Daemon_run.failed) ->
      Trials.Failed { at = f.at; repeats = f.repeats }

let attempt_of = function
  | Ok () -> Trials.Attempt_passed
  | Error (f : Daemon_run.failed) ->
      Trials.Attempt_failed
        { at = f.at; reason = f.reason; repeats = f.repeats }

let preflight_failure (plan : Swsh_engine.Plan.t) reason =
  Swsh_engine.Failure.
    {
      checkpoint_id = plan.checkpoint.checkpoint_id;
      event_index = 0;
      event_id = "start";
      reason = Handler (Engine_run.Failure.cause ~repeats:true "start" reason);
    }

let run_story ~options ~save_end plan ~log ~(backend : Wire.backend) ~on_event =
  match
    Live_story.run ~on_event ~save_end ~options ~picture:backend.viewport ~log
      plan
  with
  | Ok () -> Ok ()
  | Error (Story.Preflight reason) -> Error (preflight_failure plan reason)
  | Error (Story.Checkpoint failure) -> Error failure

let run_checkpoint ~mode ~options ~save_end (plan : Swsh_engine.Plan.t) ~log
    ~(backend : Wire.backend) report =
  match
    Swsh_engine.Plan_watch.run
      ~mode:(Trials.mode_to_string mode)
      report
      (run_story ~options ~save_end plan ~log ~backend)
  with
  | Ok () -> Ok ()
  | Error failure ->
      failed
        ~repeats:(Swsh_engine.Failure.repeats failure)
        ~at:failure.event_id
        ~reason:(Swsh_engine.Failure.reason_to_string failure.reason)

let new_game_args (e : Swsh_engine.Plan.event) =
  match (e.kind, e.way) with
  | Named_action args, Some "new_game" -> Some args
  | _ -> None

let starts_from_home (checkpoint : Swsh_engine.Plan.checkpoint) =
  List.exists (fun e -> Option.is_some (new_game_args e)) checkpoint.events

let initial_screen_of checkpoint =
  if starts_from_home checkpoint then Switch.Initial_screen.In_game_or_home
  else Switch.Initial_screen.In_game_read_only

let check_new_game_event ~options args =
  let module Choices = Swsh_actions.New_game_choices in
  let* from_plan = Choices.of_args args in
  let* choices = Choices.over_options options from_plan in
  match Choices.problem choices with Some msg -> Error msg | None -> Ok ()

let check_options ~options (plans : Swsh_engine.Plan.t list) =
  let events =
    List.concat_map
      (fun (p : Swsh_engine.Plan.t) ->
        List.filter_map new_game_args p.checkpoint.events)
      plans
  in
  if events = [] && Run_options.pairs options <> [] then
    Error Pokemon_new_game.New_game_args.refused_options
  else
    let* _ =
      Engine_expand.Table_decode.all_ok
        (List.map (check_new_game_event ~options) events)
    in
    Ok ()

let reload_save = Switch_series.reload_game_save Live_story.enter_save

let watch_run_of (progress : Series_runner.progress) = function
  | None -> progress None
  | Some true -> progress (Some Trials.Passed)
  | Some false -> progress (Some (Trials.Failed { at = ""; repeats = false }))

let run_trial ~mode ~options ~policy ~save_after_pass ~retries_override
    ~runs_dir daemons (plan : Swsh_engine.Plan.t) (trial : Series_chain.trial)
    ~progress =
  let checkpoint = plan.checkpoint in
  (* A checkpoint starting from HOME precedes the first save, so it cannot
     reload on retry. *)
  let retries =
    if starts_from_home checkpoint then 0
    else Option.value retries_override ~default:plan.retries
  in
  let save_end = Series_chain.should_save_end ~policy ~save_after_pass trial in
  let watch_run = watch_run_of progress in
  let one attempt =
    let reload_save =
      if Series_chain.needs_reload trial ~attempt then Some reload_save
      else None
    in
    Switch_series.run_attempt ~daemons ~runs_dir
      ~checkpoint_id:checkpoint.checkpoint_id
      ~mode:(Trials.mode_to_string mode)
      ~n:trial.number ~attempt
      ~already_at_start:(Series_chain.trial_already_at_start trial ~attempt)
      ~expectation:(initial_screen_of checkpoint)
      ?reload_save
      ~create_report:(fun () ->
        Swsh_engine.Plan_watch.create ~watch_run checkpoint)
      ~failed ~result_of
      (run_checkpoint ~mode ~options ~save_end plan)
  in
  let verdict, _ = Series_chain.run_attempts ~retries ~attempt_of one in
  Ok
    (match verdict with
    | Trials.Run_passed -> Ok ()
    | Trials.Run_failed { at; repeats; why } -> failed ~repeats ~at ~reason:why
    | Trials.Attempt_again ->
        failed ~repeats:true ~at:"retry" ~reason:"retries loop ended early")

let run_plans ~mode ~options ~save_after_pass ~retries_override ~runs_dir
    ~policy plans daemons =
  let hooks : _ Series_runner.hooks =
    {
      entry_id = (fun (p : Swsh_engine.Plan.t) -> p.checkpoint.checkpoint_id);
      prepare = (fun p ~next:_ -> Ok p);
      run_trial =
        run_trial ~mode ~options ~policy ~save_after_pass ~retries_override
          ~runs_dir daemons;
      trial_of;
      verdict_note = (fun _ -> "");
      on_pass = (fun _ ~next:_ _ -> ());
    }
  in
  Series_runner.run ~mode ~policy ~now_ms:Run_record.now_ms ~log:print_endline
    hooks plans

let run_series ~program ~options ~viewport plan_dir (f : unit Run_flags.flags) =
  let* mode = Run_flags.require_whole_checkpoint ~game:"SwSh" f in
  let* policy = Trials.policy ?runs:f.runs mode in
  let* viewport = viewport in
  let* range =
    Plan_folder.select_optional_range ~plan_dir ~from_id:f.from_id
      ~to_id:f.to_id
  in
  let* plans = Plan_folder.load_all ~load:load_plan ~plan_dir range.selected in
  let* () = check_options ~options plans in
  let* backend = Run_flags.daemon_backend f mode in
  let* () = Run_flags.require_switch ~game:"SwSh" backend in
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
       (run_plans ~mode ~options ~save_after_pass:f.save_after_pass
          ~retries_override:f.retries ~runs_dir:f.runs_dir ~policy plans))

let replay_attempt ~options ~save_end ~dir (plan : Swsh_engine.Plan.t)
    (backend : Wire.backend) =
  let log = Watch_report.log print_endline in
  let report = Swsh_engine.Plan_watch.create plan.checkpoint in
  let result =
    match
      Switch.Initial_screen.check ~log ~picture:backend.viewport
        (initial_screen_of plan.checkpoint)
    with
    | Error reason -> failed ~repeats:true ~at:"start" ~reason
    | Ok () ->
        run_checkpoint ~mode:Trials.Testing ~options ~save_end plan ~log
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

let replay ?(save_end = false) wirelog file args =
  let* pairs =
    Engine_expand.Table_decode.all_ok (List.map Run_options.pair args)
  in
  let* options = Run_options.check Swsh_actions.New_game_choices.decls pairs in
  let* plan = read_plan file in
  let* () = check_options ~options [ plan ] in
  let* log = Replay.log_of_file wirelog in
  Replay.check_with_backend log
    (replay_attempt ~options ~save_end ~dir:(Filename.dirname wirelog) plan)
