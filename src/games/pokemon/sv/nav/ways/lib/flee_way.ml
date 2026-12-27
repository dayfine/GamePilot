module Path = Planned_path

type off = {
  near : float;
  usual : float;
  far : float;
  farthest : float;
  rarely : float;  (** how likely the player stands as far off as these two *)
}

(* How far off the counted landing the player may stand, in seconds of running.
   *)
let off = { near = 0.53; usual = 1.05; far = 2.; farthest = 3.6; rarely = 0.12 }

type costs = { fall : float; rock : float; unseen : float; quarter : float }

(* Of a sure fall, a sure rock, a way the camera does not show, and of running at
   a right angle to the walk's direction. *)
let costs = { fall = 20.; rock = 8.; unseen = 3.; quarter = 90. }

(* Degrees from the camera's direction: further aside a wild Pokemon comes into
   the picture too late. *)
let unseen_from = 60.
let every_degrees = 15
let half_turn_degrees = 180
let straight_ms = 6_000

let share rooms =
  let met = List.filter (fun room -> room < Ground_room.touches) rooms in
  match rooms with
  | [] -> 0.
  | _ -> float_of_int (List.length met) /. float_of_int (List.length rooms)

(* How likely the way comes to one of these. *)
let likely ground places =
  let from rings = Ground_room.from_around ground ~rings places |> share in
  ((1. -. off.rarely) *. from [ 0.; off.near; off.usual ])
  +. (off.rarely *. from [ off.far; off.farthest ])

(* None for a way that cannot be run. *)
let risk ground (runs : Path.runs) path =
  let of_run { Path.places; _ } =
    (costs.fall *. likely (Ground_room.drops ground) places)
    +. (costs.rock *. likely (Ground_room.rocks ground) places)
  in
  Option.map of_run (runs path)

let straight landing heading =
  Path.straight Stays landing ~heading ~for_ms:straight_ms

let aside_of ground ~runs (landing : Sv_motion.Goal_walk.pose) ~course aside =
  let heading = course +. aside in
  let off_camera = Sv_rules.Goal_route.wrap (heading -. landing.heading) in
  let unseen =
    if Float.abs off_camera > unseen_from then costs.unseen else 0.
  in
  let path = straight landing heading in
  let with_aside risk =
    (risk +. unseen +. (Float.abs aside /. costs.quarter), path)
  in
  Option.map with_aside (risk ground runs path)

let first ground ~runs ~course (landing : Sv_motion.Goal_walk.pose) way_on =
  let asides =
    List.init
      (2 * half_turn_degrees / every_degrees)
      (fun k -> float_of_int ((k * every_degrees) - half_turn_degrees))
  in
  let on =
    Option.bind way_on (fun path ->
        Option.map (fun risk -> (risk, path)) (risk ground runs path))
  in
  let cheaper (a, way) (b, other) = if b < a then (b, other) else (a, way) in
  let ways = List.filter_map (aside_of ground ~runs landing ~course) asides in
  let first =
    Option.value on ~default:(infinity, straight landing landing.heading)
  in
  snd (List.fold_left cheaper first ways)
