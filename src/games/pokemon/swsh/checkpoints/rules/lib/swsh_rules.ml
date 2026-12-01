module Pose = Engine_rules.Zone_pose

type walk = {
  legs : Engine_rules.Stick_leg.t list;
  endpoint : Engine_rules.Stick_endpoint.t;
  wait_before_ms : int;
  earliest_end_ms : int;
}

module Action = struct
  type t = Walk of walk

  let to_string (Walk { legs; endpoint; wait_before_ms; earliest_end_ms }) =
    String.concat " "
      (("walk" :: List.map Engine_rules.Stick_leg.to_string legs)
      @ (if wait_before_ms > 0 then
           [ Printf.sprintf "after %d ms" wait_before_ms ]
         else [])
      @ [ "until " ^ Engine_rules.Stick_endpoint.name endpoint ]
      @
      if earliest_end_ms > 0 then
        [ Printf.sprintf "not before %d ms" earliest_end_ms ]
      else [])
end

module Postconditions =
  Engine_rules.Promises.With_position
    (Pose)
    (struct
      type t = unit
      type reads = unit

      let check () () = []
      let to_lines () = []
    end)

let ends_at (Action.Walk _) = None
let position = Postconditions.position
let end_place _ = None
let can_change _ _ = true
