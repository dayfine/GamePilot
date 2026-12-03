open Live_run
open Engine_series
module Trials = Engine_run.Checkpoint_trials
module Game = Sv_dex_sync.Dex_sync_game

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

let check_plans plans =
  List.fold_left
    (fun acc plan -> Result.bind acc (fun () -> Game.check_plan plan))
    (Ok ()) plans

let failed ~repeats ~at ~reason = Error Daemon_run.{ repeats; at; reason }

let result_of =
  Result.map_error (fun (f : Daemon_run.failed) -> (f.at, f.reason))

let trial_of = function
  | Ok () -> Trials.Passed
  | Error (f : Daemon_run.failed) ->
      Trials.Failed { at = f.at; repeats = f.repeats }

let run_checkpoint cfg templates checkpoint ~log ~(backend : Wire.backend)
    report =
  let game = Game.make ~log ~picture:backend.viewport ~templates cfg in
  match
    Sv_engine.Plan_watch.run ~mode:"testing" report (fun ~on_event ->
        Sv_engine.Runner.run ~on_event game checkpoint)
  with
  | Ok () -> Ok ()
  | Error failure ->
      failed
        ~repeats:(Sv_engine.Failure.repeats failure)
        ~at:failure.event_id
        ~reason:(Sv_engine.Failure.reason_to_string failure.reason)

let run_trial cfg templates ~runs_dir daemons (plan : Sv_engine.Plan.t)
    (trial : Series_chain.trial) =
  let checkpoint = plan.checkpoint in
  Ok
    (Switch_series.run_attempt ~daemons ~runs_dir
       ~checkpoint_id:checkpoint.checkpoint_id ~n:trial.number ~attempt:1
       ~already_at_start:(Series_chain.trial_already_at_start trial ~attempt:1)
       ~expectation:Switch.Initial_screen.In_game_or_home
       ~create_report:(fun () -> Sv_engine.Plan_watch.create checkpoint)
       ~failed ~result_of
       (run_checkpoint cfg templates checkpoint))

let run_plans cfg templates ~runs_dir ~policy plans daemons =
  Series_runner.run_testing ~policy ~now_ms:Run_record.now_ms ~log:print_endline
    ~entry_id:(fun (p : Sv_engine.Plan.t) -> p.checkpoint.checkpoint_id)
    ~run_trial:(run_trial cfg templates ~runs_dir daemons)
    ~trial_of plans

let single_run_policy runs =
  let* policy = Trials.policy ?runs Trials.Testing in
  if policy.runs = 1 then Ok policy
  else Error "dex-sync-sv runs one attempt at a time"

let run_series ~program ~options ~viewport plan_dir (f : unit Run_flags.flags) =
  let* () = Run_flags.require_testing_only ~game:"SV" f in
  let* policy = single_run_policy f.runs in
  let* viewport = viewport in
  let* cfg = Game.config_of_options options in
  let* templates = Home_templates.load cfg.game in
  let* range =
    Plan_folder.select_optional_range ~plan_dir ~from_id:f.from_id
      ~to_id:f.to_id
  in
  let* plans = Plan_folder.load_all ~load:load_plan ~plan_dir range.selected in
  let* () = check_plans plans in
  let* backend = Run_flags.daemon_backend f Testing in
  let* () = Run_flags.require_switch ~game:"SV" backend in
  let info =
    Run_flags.run_info ~program ~options ~from_id:range.from_id
      ~to_id:range.to_id f
  in
  Ok
    (Switch_series.run_series ~daemon:f.daemon ~runs_dir:f.runs_dir ~backend
       ~viewport ~daemon_flags:f.daemon_flags ~port:f.port ~watch:f.watch
       ~close_game:f.close_game ~info ~checkpoints:range.selected
       (run_plans cfg templates ~runs_dir:f.runs_dir ~policy plans))
