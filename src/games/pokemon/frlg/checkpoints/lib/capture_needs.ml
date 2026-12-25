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

(* What the bag must hold when neither the plan nor the catch formula says. *)
let fewest_balls = 5

let balls ~explicit_balls ~mode (plan : A.Capture_plan.t) =
  if explicit_balls then plan.max_balls
  else
    match plan.target with
    | Species s ->
        Option.value
          (A.Catch_ball_budget.required ~species:s ~ball:plan.ball ~mode)
          ~default:fewest_balls
    | Uncaught _ -> fewest_balls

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

let opens_with_spore ~options args =
  match A.Wild_calibration_catch.decode ~options ~where:"" args with
  | Ok Balls_only -> false
  | Ok Spore_first | Error _ -> true

let check_calibration_catch ~options ~shiny ~where action args =
  if shiny && action = "wild_rng" then
    A.Wild_calibration_catch.decode ~options ~where args |> Result.map ignore
  else Ok ()

let spore_lead ?(options = Run_options.none) ?(shiny = true) action args =
  if
    shiny && action = "wild_rng" && may_run_on_switch args
    && opens_with_spore ~options args
  then Some (lead_spore action)
  else None

let roamer_repel ~options action args =
  if action = "static_rng" && A.Roamer_repel.roams ~options args then
    match A.Roamer_repel.of_args args with
    | Ok repels -> Some (Need.Any_item repels)
    | Error _ -> None
  else None

let calibration_candies ~options action args =
  let count = A.Calibration_candies.of_args ~options args in
  if
    count > 0
    && List.mem action [ "static_rng"; "gift_rng"; "wild_rng" ]
    && may_run_on_switch args
  then Some (Need.Item_at_least { item = "rare-candy"; count; for_ = action })
  else None

let add_extra ~options ~shiny action args known =
  let needs =
    Option.to_list (spore_lead ~options ~shiny action args)
    @ Option.to_list (roamer_repel ~options action args)
    @ Option.to_list (calibration_candies ~options action args)
  in
  List.rev_append (List.filter (fun n -> not (List.mem n known)) needs) known

let counted_as = function "roamer_catch" -> "capture" | action -> action
