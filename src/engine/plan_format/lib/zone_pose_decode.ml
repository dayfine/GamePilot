module F = Json_field

type t = Engine_rules.Zone_pose.t

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )

(* The record's fields were read right to left: [spot] first. *)
let pose_of_plan ~where obj =
  let* () = Plan_fields.known_fields_only ~where [ "place"; "spot" ] obj in
  let* spot = F.string_opt ~where "spot" obj in
  let+ place = F.string ~where "place" obj in
  { Engine_rules.Zone_pose.place; spot }
