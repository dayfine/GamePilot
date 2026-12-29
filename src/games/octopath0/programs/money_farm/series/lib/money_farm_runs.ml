module Farm = Octopath0_money_farm.Money_farm
module Live_farm = Octopath0_money_farm.Live_farm
module Plan_folder = Engine_series.Plan_folder
module Switch_series = Live_run.Switch_series

let ( let* ) = Result.bind
let game = "Octopath 0"

(* No colour told apart: the restart takes the tile the cursor is on. *)
let any_tile : Switch.Home_screen.tile_color =
  { min = (0, 0, 0); max = (0, 0, 0) }

let load ~plan_dir id = Farm_plan.load (Plan_folder.plan_file ~plan_dir id)

let load_title ~plan_dir id =
  Result.map
    (fun (p : Farm_plan.t) -> (p.checkpoint_id, p.title))
    (load ~plan_dir id)

let number options key =
  match Run_options.find options key with
  | None -> Ok None
  | Some text -> (
      match int_of_string_opt text with
      | Some n -> Ok (Some n)
      | None -> Error (Printf.sprintf "--options %s=%s is no number" key text))

let goal_of options =
  let* rounds = number options "rounds" in
  let* money = number options "money" in
  match rounds with
  | Some paid_rounds -> Ok { Farm.paid_rounds; money }
  | None -> Error "the money farm needs --options rounds=N"

let create_report (plan : Farm_plan.t) () =
  let report =
    Watch_report.create ~checkpoint:plan.checkpoint_id [ Farm_plan.action ]
  in
  Watch_report.start_run report ~mode:"testing";
  report

let log_total ~log (p : Farm.progress) =
  log
    (Printf.sprintf "The farm ends: %d rounds paid, %d resets, %d money earned."
       p.paid p.resets p.earned)

let farm goal ~log ~picture =
  match Live_farm.game_steps ~log ~picture ~tile:any_tile with
  | Error why -> Error ("the farm cannot start", why)
  | Ok steps -> (
      match Farm.run steps goal with
      | Ok progress ->
          log_total ~log progress;
          Ok ()
      | Error { why; so_far } ->
          log_total ~log so_far;
          Error (Farm_plan.action, why))

let attempt_body goal ~log ~(backend : Wire.backend) report =
  let r = farm goal ~log ~picture:backend.viewport in
  Watch_report.end_run report ~passed:(Result.is_ok r);
  r

let run_one ~daemons ~runs_dir goal (plan : Farm_plan.t) =
  let failed ~repeats:_ ~at ~reason = Error (at, reason) in
  Result.is_ok
    (Switch_series.run_attempt ~daemons ~runs_dir
       ~checkpoint_id:plan.checkpoint_id ~n:1 ~attempt:1 ~already_at_start:false
       ~expectation:Switch.Initial_screen.In_game_or_home
       ~create_report:(create_report plan) ~failed
       ~result_of:(fun x -> x)
       (attempt_body goal))

let run_series ~program ~options ~viewport plan_dir (f : unit Run_flags.flags) =
  let* () = Run_flags.require_testing_only ~game f in
  let* from_id = Run_flags.required "--from" f.from_id in
  let* to_id = Run_flags.required "--to" f.to_id in
  let* range = Plan_folder.select_range ~plan_dir ~from_id ~to_id in
  let* backend =
    Run_flags.daemon_backend f Engine_run.Checkpoint_trials.Testing
  in
  let* () = Run_flags.require_switch ~game backend in
  let* viewport = viewport in
  let* goal = goal_of options in
  let* plans = Plan_folder.load_all ~load ~plan_dir range.selected in
  let info =
    Run_flags.run_info ~program ~from_id:range.from_id ~to_id:range.to_id
      ~options f
  in
  Ok
    (Switch_series.run_series ~daemon:f.daemon ~runs_dir:f.runs_dir ~backend
       ~viewport ~daemon_flags:f.daemon_flags ~port:f.port ~watch:f.watch
       ~close_game:f.close_game ~info ~checkpoints:range.selected
       (fun daemons ->
         List.for_all (run_one ~daemons ~runs_dir:f.runs_dir goal) plans))
