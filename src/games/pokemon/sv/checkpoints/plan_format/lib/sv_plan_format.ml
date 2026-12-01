open Engine_plan_format.Plan_fields
module T = Sv_rules
module F = Json_field

let pose_of_plan = Engine_plan_format.Zone_pose_decode.pose_of_plan
let start_of_plan = pose_of_plan
let ( let* ) = F.( let* )

let no_args_action action ~where args =
  Result.map (fun () -> action) (known_fields_only ~where [] args)

let walk ~where args =
  Result.map (fun walk -> T.Action.Walk walk) (Walk_decode.walk ~where args)

let mash_until_overworld ~where args =
  let* () = known_fields_only ~where [ "b_after_a" ] args in
  Result.map
    (fun b_after_a -> T.Action.Mash_until_overworld { b_after_a })
    (F.bool_or ~where ~default:false "b_after_a" args)

let action_of_plan ~game:_ = function
  | "opening_movie" -> Some (no_args_action T.Action.Opening_movie)
  | "walk" -> Some walk
  | "mash_until_overworld" -> Some mash_until_overworld
  | "open_menu" -> Some (no_args_action T.Action.Open_menu)
  | _ -> None

let postconditions_of_plan ~where obj = known_fields_only ~where [] obj
