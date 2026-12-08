module Pose = Engine_rules.Zone_pose

type walk_style = Steer | Free_camera

type walk = {
  legs : Engine_rules.Stick_leg.t list;
  camera : (float * float) list;
  style : walk_style;
  endpoint : Engine_rules.Stick_endpoint.t option;
  stop_on_wall : bool;
  stop_on_area : bool;
  stall_check : bool;
  wait_before_ms : int;
  earliest_end_ms : int;
  area : string option;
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
      Printf.sprintf " (the %s side)" (side_name s))

type herd = { side : side option }

module Action = struct
  type t =
    | Walk of walk
    | Walk_clearing_battles of walk
    | Walk_route of walk_route
    | Mash_until_overworld of { b_after_a : bool; timeout_ms : int option }
    | Open_menu
    | Toggle_bike
    | Turn_camera of { x : float; y : float; hold_ms : int }
    | Align_camera of { landmark : Camera_aim.landmark }
    | Herd_wooloo of herd

  let walk_prefix = function
    | Steer -> "walk"
    | Free_camera -> "free-camera-walk"

  (* A leg held with the camera turning is written [[angle, ms, x]], or
     [[angle, ms, x, y]] when the camera also tilts. *)
  let leg_to_string (leg : Engine_rules.Stick_leg.t) = function
    | 0., 0. -> Engine_rules.Stick_leg.to_string leg
    | x, 0. -> Printf.sprintf "[%g, %d, %g]" leg.angle_deg leg.walk_ms x
    | x, y -> Printf.sprintf "[%g, %d, %g, %g]" leg.angle_deg leg.walk_ms x y

  let rec legs_to_string legs camera =
    match (legs, camera) with
    | [], _ -> []
    | leg :: legs, [] -> leg_to_string leg (0., 0.) :: legs_to_string legs []
    | leg :: legs, stick :: rest ->
        leg_to_string leg stick :: legs_to_string legs rest

  let walk_to_string
      {
        legs;
        camera;
        style;
        endpoint;
        stop_on_wall;
        stop_on_area;
        stall_check;
        wait_before_ms;
        earliest_end_ms;
        area;
      } =
    let end_part =
      match (endpoint, stop_on_wall, stop_on_area) with
      | Some e, _, _ -> [ "until " ^ Engine_rules.Stick_endpoint.name e ]
      | None, true, _ -> [ "until wall" ]
      | None, false, true -> [ "until area" ]
      | None, false, false -> [ "until done" ]
    in
    String.concat " "
      ((walk_prefix style :: legs_to_string legs camera)
      @ (if wait_before_ms > 0 then
           [ Printf.sprintf "after %d ms" wait_before_ms ]
         else [])
      @ end_part
      @ (if earliest_end_ms > 0 then
           [ Printf.sprintf "not before %d ms" earliest_end_ms ]
         else [])
      @ (if stall_check then [] else [ "without stall check" ])
      @ match area with None -> [] | Some name -> [ "in " ^ name ])

  let walk_route_to_string { map; from_node; to_node; route_style; last_stop } =
    let last_part =
      match last_stop with
      | None -> ""
      | Some stop -> " until " ^ Route_stop.name stop
    in
    Printf.sprintf "%s-route %s: %s -> %s%s" (walk_prefix route_style) map
      from_node to_node last_part

  let plain_to_string = function
    | Toggle_bike -> "press + (Rotom Bike on or off)"
    | _ -> "open menu"

  let turn_to_string x y =
    match (x, y) with
    | 0., _ -> Printf.sprintf "y %g" y
    | _, 0. -> if x > 0. then "right" else "left"
    | _ -> Printf.sprintf "x %g y %g" x y

  let to_string = function
    | Walk w -> walk_to_string w
    | Walk_clearing_battles w -> "battle-" ^ walk_to_string w
    | Walk_route r -> walk_route_to_string r
    | Mash_until_overworld { b_after_a = true; _ } -> "mash A/B until overworld"
    | Mash_until_overworld { b_after_a = false; _ } -> "mash A until overworld"
    | (Open_menu | Toggle_bike) as plain -> plain_to_string plain
    | Turn_camera { x; y; hold_ms } ->
        Printf.sprintf "turn camera %s for %d ms" (turn_to_string x y) hold_ms
    | Align_camera { landmark } ->
        Printf.sprintf "aim camera at %s (x %d, within %d px)" landmark.template
          landmark.target_x landmark.tolerance_px
    | Herd_wooloo { side } -> "herd Wooloo" ^ side_text side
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

(* 50 ms of full tilt moves the camera about 122 px and the shortest tap
   (30 ms) about 60 px. Aim a little short so a tap does not overshoot; the
   next tap closes the rest. *)
let camera_tap_rate : Camera_aim.tap_rate =
  {
    ms_per_hundred_px = 35;
    min_tap_ms = 30;
    max_tap_ms = 250;
    min_tap_px = 60;
    right_moves_scene_left = true;
  }
