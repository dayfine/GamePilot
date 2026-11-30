open Live_run
open Engine_series
module Trials = Engine_run.Checkpoint_trials
module Story = Sv_autostory.Story_checkpoint

let ( let* ) = Result.bind

let read_plan file =
  let* plan = Sv_engine.Plan_decode.load file in
  if plan.game = "sv" then Ok plan
  else Error (file ^ ": expected an SV checkpoint")

let load_plan ~plan_dir id =
  let* plan = read_plan (Plan_folder.plan_file ~plan_dir id) in
  if plan.checkpoint.checkpoint_id = id then Ok plan
  else Error (id ^ ": checkpoint id differs from filename")

let load_title ~plan_dir id =
  let* plan = load_plan ~plan_dir id in
  Ok (id, plan.checkpoint.title)

let start_screen = Switch.Initial_screen.In_game_read_only
let failed ~repeats ~at ~reason = Error Daemon_run.{ repeats; at; reason }

let result_of =
  Result.map_error (fun (f : Daemon_run.failed) -> (f.at, f.reason))

let trial_of = function
  | Ok () -> Trials.Passed
  | Error (f : Daemon_run.failed) ->
      Trials.Failed { at = f.at; repeats = f.repeats }

let run_checkpoint ~l_stick_png checkpoint ~log ~backend report =
  let run ~on_event =
    Story.run ~on_event ~log ~backend ~l_stick_png checkpoint
  in
  match Sv_engine.Plan_watch.run ~mode:"testing" report run with
  | Ok () -> Ok ()
  | Error failure ->
      failed
        ~repeats:(Sv_engine.Failure.repeats failure)
        ~at:failure.event_id
        ~reason:(Sv_engine.Failure.reason_to_string failure.reason)

let run_trial ~l_stick_png ~runs_dir daemons (plan : Sv_engine.Plan.t)
    (trial : Series_chain.trial) =
  let checkpoint = plan.checkpoint in
  Ok
    (Switch_series.run_attempt_with_backend ~daemons ~runs_dir
       ~checkpoint_id:checkpoint.checkpoint_id ~n:trial.number ~attempt:1
       ~already_at_start:(Series_chain.trial_already_at_start trial ~attempt:1)
       ~expectation:start_screen
       ~create_report:(fun () -> Sv_engine.Plan_watch.create checkpoint)
       ~failed ~result_of
       (run_checkpoint ~l_stick_png checkpoint))

let run_plans ~runs_dir ~policy ~l_stick_png plans daemons =
  Series_runner.run_testing ~policy ~now_ms:Run_record.now_ms ~log:print_endline
    ~entry_id:(fun (p : Sv_engine.Plan.t) -> p.checkpoint.checkpoint_id)
    ~run_trial:(run_trial ~l_stick_png ~runs_dir daemons)
    ~trial_of plans

let opening_policy runs =
  let* policy = Trials.policy ?runs Trials.Testing in
  if policy.runs = 1 then Ok policy
  else
    Error
      "SV opening precedes the first save: each trial needs a separately \
       prepared new game"

let read_prompt () =
  Repo_io.Repo_files.read_bytes Sv_readers.Left_stick_prompt.template_path

let run_series ~program ~options ~viewport plan_dir (f : unit Run_flags.flags) =
  let* () = Run_flags.require_testing_only ~game:"SV" f in
  let* policy = opening_policy f.runs in
  let* viewport = viewport in
  let* range =
    Plan_folder.select_optional_range ~plan_dir ~from_id:f.from_id
      ~to_id:f.to_id
  in
  let* plans = Plan_folder.load_all ~load:load_plan ~plan_dir range.selected in
  let* backend = Run_flags.daemon_backend f Testing in
  let* () = Run_flags.require_switch ~game:"SV" backend in
  let* l_stick_png = read_prompt () in
  let info =
    Run_flags.run_info ~program ~options ~from_id:range.from_id
      ~to_id:range.to_id f
  in
  Ok
    (Switch_series.run_series ~daemon:f.daemon ~runs_dir:f.runs_dir ~backend
       ~viewport ~daemon_flags:f.daemon_flags ~port:f.port ~watch:f.watch
       ~close_game:f.close_game ~info ~checkpoints:range.selected
       (run_plans ~runs_dir:f.runs_dir ~policy ~l_stick_png plans))

let replay_attempt ~dir ~l_stick_png checkpoint (backend : Wire.backend) =
  let log = Watch_report.log print_endline in
  let report = Sv_engine.Plan_watch.create checkpoint in
  let result =
    match
      Switch.Initial_screen.check ~log ~picture:backend.viewport start_screen
    with
    | Error reason -> failed ~repeats:true ~at:"start" ~reason
    | Ok () -> run_checkpoint ~l_stick_png checkpoint ~log ~backend report
  in
  match result with
  | Ok () -> Ok 0
  | Error failure ->
      Daemon_run.save_failure ~log
        Run_record.{ dir; name = Filename.basename dir }
        ~save_states:false;
      log (failure.at ^ ": " ^ failure.reason);
      Ok 1

let replay wirelog file args =
  if args <> [] then Error "SV replay takes a wire log and a checkpoint plan"
  else
    let* plan = read_plan file in
    let* log = Replay.log_of_file wirelog in
    let* l_stick_png = read_prompt () in
    Replay.check_with_backend log
      (replay_attempt ~dir:(Filename.dirname wirelog) ~l_stick_png
         plan.checkpoint)
