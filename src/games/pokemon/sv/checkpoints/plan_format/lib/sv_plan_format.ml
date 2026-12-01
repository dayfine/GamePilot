open Engine_plan_format.Plan_fields
module T = Sv_rules

let pose_of_plan = Engine_plan_format.Zone_pose_decode.pose_of_plan
let start_of_plan = pose_of_plan

let no_args_action action ~where args =
  Result.map (fun () -> action) (known_fields_only ~where [] args)

let action_of_plan ~game:_ = function
  | "opening_movie" -> Some (no_args_action T.Action.Opening_movie)
  | _ -> None

let postconditions_of_plan ~where obj = known_fields_only ~where [] obj
