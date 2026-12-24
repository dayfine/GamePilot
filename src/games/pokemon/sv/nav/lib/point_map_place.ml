module Route = Sv_rules.Goal_route

type stand = { player : Goal_walk.pose; tilt : float }
type measured = { tilt : float; behind : float }

(* The follow camera comes nearer the player as it looks up. The same table as
   RIG_TILT and RIG_BACK in dev/sv/scene_points.py. *)
let behind_by_tilt =
  [
    { tilt = -10.; behind = 0.52 };
    { tilt = 2.; behind = 0.59 };
    { tilt = 12.; behind = 0.63 };
    { tilt = 20.; behind = 0.68 };
    { tilt = 30.; behind = 0.75 };
    { tilt = 43.; behind = 0.92 };
  ]

let between a b ~tilt =
  let share = (tilt -. a.tilt) /. (b.tilt -. a.tilt) in
  a.behind +. (share *. (b.behind -. a.behind))

let camera_behind ~tilt =
  let rec look = function
    | a :: _ when tilt <= a.tilt -> a.behind
    | a :: (b :: _ as rest) ->
        if tilt < b.tilt then between a b ~tilt else look rest
    | [ last ] -> last.behind
    | [] -> 0.
  in
  look behind_by_tilt

let half_turn = 180.
let radians deg = deg *. Float.pi /. half_turn

(* The player's place on the map's ground: right and ahead in the map's axes. *)
let in_map (camera : Wire.Camera_place.camera) =
  let behind = camera_behind ~tilt:camera.tilt and yaw = radians camera.yaw in
  (camera.x +. (behind *. sin yaw), camera.z +. (behind *. cos yaw))

(* The step from the map's own player to ours is in the map's axes, so it turns
   by the map's heading; ours would swing it by the angle between the two
   cameras. *)
let player (stand : stand) (camera : Wire.Camera_place.camera) : Goal_walk.pose
    =
  let right, ahead = in_map camera in
  let ahead = ahead -. camera_behind ~tilt:stand.tilt in
  let from = stand.player in
  let turned = radians from.heading in
  {
    x = from.x +. (right *. cos turned) +. (ahead *. sin turned);
    y = from.y -. (right *. sin turned) +. (ahead *. cos turned);
    heading = Route.wrap (from.heading +. camera.yaw);
  }
