module Game = Switch_delete_save.Delete_save_game
module Plan_folder = Engine_series.Plan_folder
module Switch_series = Live_run.Switch_series

let ( let* ) = Result.bind

let default_tile : Switch.Home_screen.tile_color =
  { min = (0, 0, 0); max = (0, 0, 0) }

let load_title ~plan_dir id =
  Result.map
    (fun (p : Game.plan) -> (p.checkpoint_id, p.title))
    (Game.load_plan (Plan_folder.plan_file ~plan_dir id))

let target_of ~read_icon options =
  match Run_options.find options "game" with
  | None -> Error "switch.delete-save: missing required option --options game=G"
  | Some key ->
      let* icon_png = read_icon key in
      Ok { Switch.Delete_save.key; icon_png }

let create_report (plan : Game.plan) () =
  let report =
    Watch_report.create ~checkpoint:plan.checkpoint_id [ "delete_save" ]
  in
  Watch_report.start_run report ~mode:"testing";
  report

let attempt_body target ~log ~(backend : Wire.backend) report =
  let steps =
    Game.live_game_steps ~log ~picture:backend.viewport ~tile:default_tile
      target
  in
  let r = Game.run steps in
  Watch_report.end_run report ~passed:(Result.is_ok r);
  r

let run_one ~daemons ~runs_dir target (plan : Game.plan) =
  let result_of x = x in
  let failed ~repeats:_ ~at ~reason = Error (at, reason) in
  let outcome =
    Switch_series.run_attempt ~daemons ~runs_dir
      ~checkpoint_id:plan.checkpoint_id ~n:1 ~attempt:1 ~already_at_start:false
      ~expectation:Switch.Initial_screen.In_game_or_home
      ~create_report:(create_report plan) ~failed ~result_of
      (attempt_body target)
  in
  Result.is_ok outcome

let run_plans ~runs_dir target plans daemons =
  List.for_all (run_one ~daemons ~runs_dir target) plans

let run_series ~read_icon ~program:program_fields ~options ~viewport plan_dir
    (f : unit Run_flags.flags) =
  let* () = Run_flags.require_testing_only ~game:"Switch" f in
  let* from_id = Run_flags.required "--from" f.from_id in
  let* to_id = Run_flags.required "--to" f.to_id in
  let* range = Plan_folder.select_range ~plan_dir ~from_id ~to_id in
  let* backend =
    Run_flags.daemon_backend f Engine_run.Checkpoint_trials.Testing
  in
  let* () = Run_flags.require_switch ~game:"Switch" backend in
  let* viewport = viewport in
  let* target = target_of ~read_icon options in
  let* plans =
    Plan_folder.load_all
      ~load:(fun ~plan_dir id ->
        Game.load_plan (Plan_folder.plan_file ~plan_dir id))
      ~plan_dir range.selected
  in
  let info =
    Run_flags.run_info ~program:program_fields ~from_id:range.from_id
      ~to_id:range.to_id ~options f
  in
  Ok
    (Switch_series.run_series ~daemon:f.daemon ~runs_dir:f.runs_dir ~backend
       ~viewport ~daemon_flags:f.daemon_flags ~port:f.port ~watch:f.watch
       ~close_game:f.close_game ~info ~checkpoints:range.selected
       (run_plans ~runs_dir:f.runs_dir target plans))
