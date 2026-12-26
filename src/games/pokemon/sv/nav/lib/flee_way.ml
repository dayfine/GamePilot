module Walk = Sv_rules.Walk_args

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

let straight degrees : Walk.stick_move list =
  let x, y = Aimed_stick.toward degrees in
  [
    {
      x;
      y;
      right_stick = (0., 0.);
      hold_ms = straight_ms;
      jump = false;
      dash = false;
    };
  ]

let share rooms =
  let met = List.filter (fun room -> room < Ground_room.touches) rooms in
  match rooms with
  | [] -> 0.
  | _ -> float_of_int (List.length met) /. float_of_int (List.length rooms)

(* How likely the way comes to one of these. *)
let likely ground landing moves =
  let from rings =
    Ground_room.from_around ground ~before:(0., 0.) ~rings landing moves
    |> share
  in
  ((1. -. off.rarely) *. from [ 0.; off.near; off.usual ])
  +. (off.rarely *. from [ off.far; off.farthest ])

let risk ground landing moves =
  (costs.fall *. likely (Ground_room.drops ground) landing moves)
  +. (costs.rock *. likely (Ground_room.rocks ground) landing moves)

let aside_of ground (landing : Goal_walk.pose) ~course aside =
  let degrees = Sv_rules.Goal_route.wrap (course +. aside -. landing.heading) in
  let unseen = if Float.abs degrees > unseen_from then costs.unseen else 0. in
  let moves = straight degrees in
  ( risk ground landing moves +. unseen +. (Float.abs aside /. costs.quarter),
    moves )

let first ground ~course landing way_on =
  let asides =
    List.init
      (2 * half_turn_degrees / every_degrees)
      (fun k -> float_of_int ((k * every_degrees) - half_turn_degrees))
  in
  let on =
    Option.map (fun moves -> (risk ground landing moves, moves)) way_on
  in
  let cheaper (a, way) (b, other) = if b < a then (b, other) else (a, way) in
  let ways = List.map (aside_of ground landing ~course) asides in
  let first = Option.value on ~default:(infinity, straight 0.) in
  snd (List.fold_left cheaper first ways)
