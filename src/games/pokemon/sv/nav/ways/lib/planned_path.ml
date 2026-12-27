module Route = Sv_rules.Goal_route

type camera = Turns | Follows | Stays
type ending = Last_point | After_ms of int

type t = {
  from : Sv_motion.Goal_walk.pose;
  points : Route.point list;
  camera : camera;
  ending : ending;
}

(* Seconds of running: a point so far ahead gives a direction. *)
let far_ahead = 100.
let half_turn = 180.

let straight camera (from : Sv_motion.Goal_walk.pose) ~heading ~for_ms =
  let angle = heading *. Float.pi /. half_turn in
  let far : Route.point =
    {
      x = from.x +. (far_ahead *. sin angle);
      y = from.y +. (far_ahead *. cos angle);
    }
  in
  { from; points = [ far ]; camera; ending = After_ms for_ms }

let first ms t =
  match t.ending with
  | After_ms sooner when sooner <= ms -> t
  | After_ms _ | Last_point -> { t with ending = After_ms ms }

let rec from_along along at passed = function
  | (p : Route.point) :: (_ :: _ as rest) ->
      let there = along +. Route.distance at p in
      if there < passed then from_along there p passed rest else p :: rest
  | last -> last

(* The axes of a line are the other way round. *)
let rest_from t (at : Route.point) =
  let start : Route.point = { x = t.from.x; y = t.from.y } in
  let on_line (p : Route.point) = (p.y, p.x) in
  let line =
    Sv_motion.Recorded_path.of_points (List.map on_line (start :: t.points))
  in
  let passed = (Sv_motion.Recorded_path.place line (on_line at)).along in
  { t with points = from_along 0. start passed t.points }

type run = { places : Route.point list; lasts_ms : int }
type runs = t -> run option
