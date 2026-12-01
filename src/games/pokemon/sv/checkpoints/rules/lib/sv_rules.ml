module Pose = Engine_rules.Zone_pose

module Action = struct
  type t = Opening_movie

  let to_string Opening_movie = "opening_movie"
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
