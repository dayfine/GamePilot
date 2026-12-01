open Engine_plan_format
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )
let known ~where allowed obj = Plan_fields.known_fields_only ~where allowed obj

module Walk_decode = struct
  type t = Toy_rules.Toy_walk.t

  let names = [ "walk" ]

  let walk ~where args =
    let* () = known ~where [ "toward"; "until" ] args in
    let* until = F.string ~where "until" args in
    let+ toward = F.string ~where "toward" args in
    { Toy_rules.Toy_walk.toward; until }

  let of_plan = function "walk" -> Some walk | _ -> None
end

module Inn_decode = struct
  type t = Toy_rules.Toy_inn.t

  let names = [ "rest"; "buy" ]

  let rest ~where args =
    let+ () = known ~where [] args in
    Toy_rules.Toy_inn.Rest

  let buy ~where args =
    let* () = known ~where [ "item" ] args in
    let+ item = F.string ~where "item" args in
    Toy_rules.Toy_inn.Buy item

  let of_plan = function "rest" -> Some rest | "buy" -> Some buy | _ -> None
end

module Promises_decode = struct
  type t = Toy_rules.Toy_promises.t

  let keys = [ "gold"; "flags"; "sign" ]

  let gold ~where obj =
    match F.find "gold" obj with
    | None -> Ok None
    | Some _ ->
        let+ gold = F.int ~where "gold" obj in
        Some (Engine_postcondition.Count.Gained gold)

  let promises_of_plan ~where obj =
    let* sign = F.string_opt ~where "sign" obj in
    let* flags =
      Option.fold ~none:(Ok [])
        ~some:(F.strings (where ^ "flags"))
        (F.find "flags" obj)
    in
    let+ gold = gold ~where obj in
    { Toy_rules.Toy_promises.gold; flags; sign }
end

module T = Toy_rules

let parts =
  Action_parts.
    [
      Part ((module Builtin_action_decode), fun a -> Toy_rules.Action.Story a);
      Part ((module Walk_decode), fun w -> Toy_rules.Action.Walk w);
      Part ((module Inn_decode), fun i -> Toy_rules.Action.Inn i);
    ]

let pose_of_plan = Zone_pose_decode.pose_of_plan
let start_of_plan = Zone_pose_decode.pose_of_plan
let action_of_plan ~game:_ = Action_parts.action_of_plan parts

include With_position_decode.Make (Zone_pose_decode) (Promises_decode)
