module Pose = Engine_rules.Zone_pose

type walk_style = Steer | Free_camera

type walk = {
  legs : Engine_rules.Stick_leg.t list;
  style : walk_style;
  endpoint : Engine_rules.Stick_endpoint.t option;
  stop_on_wall : bool;
  wait_before_ms : int;
  earliest_end_ms : int;
}

module Action = struct
  type t =
    | Walk of walk
    | Walk_clearing_battles of walk
    | Mash_until_overworld of { b_after_a : bool }
    | Open_menu

  let walk_prefix = function
    | Steer -> "walk"
    | Free_camera -> "free-camera-walk"

  let walk_to_string
      { legs; style; endpoint; stop_on_wall; wait_before_ms; earliest_end_ms } =
    let end_part =
      match (endpoint, stop_on_wall) with
      | Some e, _ -> [ "until " ^ Engine_rules.Stick_endpoint.name e ]
      | None, true -> [ "until wall" ]
      | None, false -> [ "until done" ]
    in
    String.concat " "
      ((walk_prefix style :: List.map Engine_rules.Stick_leg.to_string legs)
      @ (if wait_before_ms > 0 then
           [ Printf.sprintf "after %d ms" wait_before_ms ]
         else [])
      @ end_part
      @
      if earliest_end_ms > 0 then
        [ Printf.sprintf "not before %d ms" earliest_end_ms ]
      else [])

  let to_string = function
    | Walk w -> walk_to_string w
    | Walk_clearing_battles w -> "battle-" ^ walk_to_string w
    | Mash_until_overworld { b_after_a = true } -> "mash A/B until overworld"
    | Mash_until_overworld { b_after_a = false } -> "mash A until overworld"
    | Open_menu -> "open menu"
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

let ends_at _ = None
let position = Postconditions.position
let end_place _ = None
let can_change _ _ = true
