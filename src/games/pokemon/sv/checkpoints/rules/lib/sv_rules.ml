module Pose = Engine_rules.Zone_pose
module Walk_args = Walk_args

module Action = struct
  type t =
    | Opening_movie
    | Walk of Walk_args.t
    | Mash_until_overworld of { b_after_a : bool }
    | Open_menu

  let to_string = function
    | Opening_movie -> "opening_movie"
    | Walk walk -> Walk_args.to_string walk
    | Mash_until_overworld { b_after_a = false } -> "mash_until_overworld"
    | Mash_until_overworld { b_after_a = true } ->
        "mash_until_overworld b_after_a"
    | Open_menu -> "open_menu"
end

module Postconditions = struct
  type t = unit
  type reads = unit

  let check () () = []
  let to_lines () = []
end

let ends_at _ = None
let position () = None
let end_place () = None

(* No action here is known not to make a promise of a change: each is
   checked unless every event was skipped. *)
let can_change (_ : Action.t Engine_rules.Event_action.t)
    (_ : Engine_postcondition.Postcondition.result) =
  true
