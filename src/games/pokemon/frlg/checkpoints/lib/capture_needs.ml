module A = Frlg_actions

let catch_mode_arg args =
  match Json_field.find "catch_mode" args with
  | Some (`String s) -> Some s
  | _ -> None

let mode ?(shiny = true) action args =
  if not shiny then A.Catch_ball_budget.Throw_only
  else
    match action with
    | "wild_rng" | "static_rng" ->
        A.Catch_ball_budget.catch_mode_of_string (catch_mode_arg args)
    | _ -> A.Catch_ball_budget.Throw_only

let balls ~explicit_balls ~mode (plan : A.Capture_plan.t) =
  if explicit_balls then plan.max_balls
  else
    match plan.target with
    | Species s ->
        Option.value
          (A.Catch_ball_budget.required ~species:s ~ball:plan.ball ~mode)
          ~default:plan.max_balls
    | Uncaught _ -> plan.max_balls

let lead_spore action =
  Need.Lead_move
    {
      move = A.Wild_calibration_catch.spore;
      move_slot = A.Wild_calibration_catch.spore_move_slot;
      for_ = action;
    }

let may_run_on_switch args =
  match Json_field.find "frame_model" args with
  | None | Some (`String "switch") -> true
  | Some _ -> false

let spore_lead ?(shiny = true) action args =
  if shiny && action = "wild_rng" && may_run_on_switch args then
    Some (lead_spore action)
  else None
