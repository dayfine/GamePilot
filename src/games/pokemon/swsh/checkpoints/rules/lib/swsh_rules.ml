module Pose = Engine_rules.Zone_pose

type walk_style = Steer | Free_camera

type walk = {
  legs : Engine_rules.Stick_leg.t list;
  style : walk_style;
  endpoint : Engine_rules.Stick_endpoint.t option;
  stop_on_wall : bool;
  stall_check : bool;
  wait_before_ms : int;
  earliest_end_ms : int;
}

module Route_stop = struct
  type t = Wall | Dialog | Door | Trainer_pan | Time

  let all = [ Wall; Dialog; Door; Trainer_pan; Time ]

  let name = function
    | Wall -> "wall"
    | Dialog -> "dialog"
    | Door -> "door"
    | Trainer_pan -> "trainer_pan"
    | Time -> "time"
end

type walk_route = {
  map : string;
  from_node : string;
  to_node : string;
  route_style : walk_style;
  last_stop : Route_stop.t option;
}

type side = West | East

let side_name = function West -> "west" | East -> "east"

let side_text =
  Option.fold ~none:"" ~some:(fun s ->
      Printf.sprintf "; the %s side" (side_name s))

type herd = {
  max_steps : int;
  stall_steps : int;
  lanes : int;
  step_ms : int;
  lane_ms : int;
  max_sweeps : int;
  south_wall : bool;
  side : side option;
}

module Action = struct
  type t =
    | Walk of walk
    | Walk_clearing_battles of walk
    | Walk_route of walk_route
    | Mash_until_overworld of { b_after_a : bool; timeout_ms : int option }
    | Open_menu
    | Turn_camera of { x : float; hold_ms : int }
    | Align_camera of { landmark : Camera_aim.landmark }
    | Herd_wooloo of herd

  let walk_prefix = function
    | Steer -> "walk"
    | Free_camera -> "free-camera-walk"

  let walk_to_string
      {
        legs;
        style;
        endpoint;
        stop_on_wall;
        stall_check;
        wait_before_ms;
        earliest_end_ms;
      } =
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
      @ (if earliest_end_ms > 0 then
           [ Printf.sprintf "not before %d ms" earliest_end_ms ]
         else [])
      @ if stall_check then [] else [ "without stall check" ])

  let walk_route_to_string { map; from_node; to_node; route_style; last_stop } =
    let last_part =
      match last_stop with
      | None -> ""
      | Some stop -> " until " ^ Route_stop.name stop
    in
    Printf.sprintf "%s-route %s: %s -> %s%s" (walk_prefix route_style) map
      from_node to_node last_part

  let to_string = function
    | Walk w -> walk_to_string w
    | Walk_clearing_battles w -> "battle-" ^ walk_to_string w
    | Walk_route r -> walk_route_to_string r
    | Mash_until_overworld { b_after_a = true; _ } -> "mash A/B until overworld"
    | Mash_until_overworld { b_after_a = false; _ } -> "mash A until overworld"
    | Open_menu -> "open menu"
    | Turn_camera { x; hold_ms } ->
        Printf.sprintf "turn camera %s for %d ms"
          (if x > 0. then "right" else "left")
          hold_ms
    | Align_camera { landmark } ->
        Printf.sprintf "aim camera at %s (x %d, within %d px)" landmark.template
          landmark.target_x landmark.tolerance_px
    | Herd_wooloo
        {
          max_steps;
          stall_steps;
          lanes;
          step_ms;
          lane_ms;
          max_sweeps;
          south_wall;
          side;
        } ->
        Printf.sprintf
          "herd Wooloo (%d lanes %d ms apart from the %s, in %d ms steps; at \
           most %d steps, %d without progress, %d sweeps without progress%s)"
          lanes lane_ms
          (if south_wall then "south wall" else "start row")
          step_ms max_steps stall_steps max_sweeps (side_text side)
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

(* Measured on 02.01 (2026-12-05): 50 ms of full tilt moved the station clock
   122 px and the shortest tap (30 ms) about 60 px. Aim a little short so a tap
   does not overshoot; the next tap closes the rest. *)
let camera_tap_rate : Camera_aim.tap_rate =
  {
    ms_per_hundred_px = 35;
    min_tap_ms = 30;
    max_tap_ms = 250;
    min_tap_px = 60;
    right_moves_scene_left = true;
  }
