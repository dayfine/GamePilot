open Engine_plan_format.Plan_fields
module T = Bdsp_rules

let pose_of_plan = Engine_plan_format.Zone_pose_decode.pose_of_plan
let start_of_plan = pose_of_plan

let no_args_action action ~where args =
  Result.map (fun () -> action) (known_fields_only ~where [] args)

let action_of_plan ~game:_ = function
  | "save_game" -> Some (no_args_action T.Action.Save_game)
  | "underground_farm" -> Some (no_args_action T.Action.Underground_farm)
  | "static_rng" -> Some (no_args_action T.Action.Static_rng)
  | "battle_catch" -> Some (no_args_action T.Action.Battle_catch)
  | _ -> None

let postconditions_of_plan ~where obj = known_fields_only ~where [] obj
