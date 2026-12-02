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

let preflight_failure (plan : Swsh_engine.Plan.t) reason =
  Swsh_engine.Failure.
    {
      checkpoint_id = plan.checkpoint.checkpoint_id;
      event_index = 0;
      event_id = "start";
      reason = Handler (Engine_run.Failure.cause ~repeats:true "start" reason);
    }

let run_story ~save_end plan ~log ~(backend : Wire.backend) ~on_event =
  match
    Live_story.run ~on_event ~save_end ~picture:backend.viewport ~log plan
  with
  | Ok () -> Ok ()
  | Error (Story.Preflight reason) -> Error (preflight_failure plan reason)
  | Error (Story.Checkpoint failure) -> Error failure

let run_checkpoint ~save_end (plan : Swsh_engine.Plan.t) ~log
    ~(backend : Wire.backend) report =
  match
    Swsh_engine.Plan_watch.run ~mode:"testing" report
      (run_story ~save_end plan ~log ~backend)
  with
  | Ok () -> Ok ()
  | Error failure ->
      failed
        ~repeats:(Swsh_engine.Failure.repeats failure)
        ~at:failure.event_id
        ~reason:(Swsh_engine.Failure.reason_to_string failure.reason)

let initial_screen_of checkpoint_id =
  if checkpoint_id = "00.00-new-game" then Switch.Initial_screen.In_game_or_home
  else Switch.Initial_screen.In_game_read_only

let run_trial ~save_end ~runs_dir daemons (plan : Swsh_engine.Plan.t)
    (trial : Series_chain.trial) =
  let checkpoint = plan.checkpoint in
  Ok
    (Switch_series.run_attempt ~daemons ~runs_dir
       ~checkpoint_id:checkpoint.checkpoint_id ~n:trial.number ~attempt:1
       ~already_at_start:(Series_chain.trial_already_at_start trial ~attempt:1)
       ~expectation:(initial_screen_of checkpoint.checkpoint_id)
       ~create_report:(fun () -> Swsh_engine.Plan_watch.create checkpoint)
       ~failed ~result_of
       (run_checkpoint ~save_end plan))

let run_plans ~save_end ~runs_dir ~policy plans daemons =
  Series_runner.run_testing ~policy ~now_ms:Run_record.now_ms ~log:print_endline
    ~entry_id:(fun (p : Swsh_engine.Plan.t) -> p.checkpoint.checkpoint_id)
    ~run_trial:(run_trial ~save_end ~runs_dir daemons)
    ~trial_of plans

let run_series ~program ~options ~viewport plan_dir (f : unit Run_flags.flags) =
  let* () = Run_flags.require_testing_only ~game:"SwSh" f in
  let* policy = Trials.policy ?runs:f.runs Trials.Testing in
  let* viewport = viewport in
  let* range =
    Plan_folder.select_optional_range ~plan_dir ~from_id:f.from_id
      ~to_id:f.to_id
  in
  let* plans = Plan_folder.load_all ~load:load_plan ~plan_dir range.selected in
  let* backend = Run_flags.daemon_backend f Testing in
  let* () = Run_flags.require_switch ~game:"SwSh" backend in
  let info =
    Run_flags.run_info ~program ~options ~from_id:range.from_id
      ~to_id:range.to_id f
  in
  Ok
    (Switch_series.run_series ~daemon:f.daemon ~runs_dir:f.runs_dir ~backend
       ~viewport ~daemon_flags:f.daemon_flags ~port:f.port ~watch:f.watch
       ~close_game:f.close_game ~info ~checkpoints:range.selected
       (run_plans ~save_end:f.save_after_pass ~runs_dir:f.runs_dir ~policy plans))

let replay_attempt ~save_end ~dir (plan : Swsh_engine.Plan.t)
    (backend : Wire.backend) =
  let log = Watch_report.log print_endline in
  let report = Swsh_engine.Plan_watch.create plan.checkpoint in
  let result =
    match
      Switch.Initial_screen.check ~log ~picture:backend.viewport
        Switch.Initial_screen.In_game_read_only
    with
    | Error reason -> failed ~repeats:true ~at:"start" ~reason
    | Ok () -> run_checkpoint ~save_end plan ~log ~backend report
  in
  match result with
  | Ok () -> Ok 0
  | Error failure ->
      Daemon_run.save_failure ~log
        Run_record.{ dir; name = Filename.basename dir }
        ~save_states:false;
      log (failure.at ^ ": " ^ failure.reason);
      Ok 1

let replay ?(save_end = false) wirelog file _args =
  let* plan = read_plan file in
  let* log = Replay.log_of_file wirelog in
  Replay.check_with_backend log
    (replay_attempt ~save_end ~dir:(Filename.dirname wirelog) plan)
