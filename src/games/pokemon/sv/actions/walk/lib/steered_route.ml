module Leg = Stick_walk.Map_leg

let ( let* ) = Result.bind

type walk = {
  map : Map_walk.game_steps;
  rider : Steer_ride.rider;
  name : string;
  by : Stick_walk.Move_method.t;
  confirm : string list;
  physics : Stick_walk.Move_physics.t;
}

let log w line = w.map.log ("SV " ^ w.name ^ ": " ^ line)

let reads w : Walk_reads.game_steps =
  {
    read_position = w.map.read_position;
    read_on_map = w.map.read_on_map;
    wait_ms = w.map.wait_ms;
    log = log w;
  }

(* The points up to the first confirm one (it included), and the rest: a
   ride stops at a confirm point to check it. *)
let rec split_run confirm = function
  | [] -> ([], [])
  | (p : Leg.waypoint) :: rest when List.mem p.name confirm -> ([ p ], rest)
  | p :: rest ->
      let run, after = split_run confirm rest in
      (p :: run, after)

let rec drop n l =
  match l with _ :: rest when n > 0 -> drop (n - 1) rest | _ -> l

let rec last_pin ~prev = function
  | [] -> prev
  | [ (p : Leg.waypoint) ] -> p.pin
  | _ :: rest -> last_pin ~prev rest

(* The point steered at lies [lookahead_ms] of travel ahead on the route. *)
let lookahead_ms = 1500

(* The route: [prev] then the points; segment [k] runs to point [k]. *)
type route = { corners : Leg.point array; radii : float array }

let route ~physics ~prev (waypoints : Leg.waypoint list) =
  let arrive = physics.Stick_walk.Move_physics.arrive_within in
  {
    corners =
      Array.of_list
        (prev :: List.map (fun (w : Leg.waypoint) -> w.pin) waypoints);
    radii =
      Array.of_list
        (List.map
           (fun (w : Leg.waypoint) -> Float.max arrive w.stop_radius)
           waypoints);
  }

let points r = Array.length r.radii

(* How far along segment [k] [p] lies: 0 at its start, 1 at its point. *)
let along r k (p : Leg.point) =
  let a = r.corners.(k) and b = r.corners.(k + 1) in
  let dx = b.x -. a.x and dy = b.y -. a.y in
  let len2 = (dx *. dx) +. (dy *. dy) in
  if len2 = 0. then 1.
  else (((p.x -. a.x) *. dx) +. ((p.y -. a.y) *. dy)) /. len2

let on_segment r k t : Leg.point =
  let a = r.corners.(k) and b = r.corners.(k + 1) in
  let t = Float.max 0. (Float.min 1. t) in
  { x = a.x +. (t *. (b.x -. a.x)); y = a.y +. (t *. (b.y -. a.y)) }

let nearest_segment r p =
  let best = ref 0 in
  for k = 1 to points r - 1 do
    let d k = Walk_reads.distance p (on_segment r k (along r k p)) in
    if d k < d !best then best := k
  done;
  !best

(* A point is passed within its radius, or once the read is past it along
   its segment; never stopped at. *)
let rec passed r k p =
  if k >= points r then k
  else if
    Walk_reads.distance p r.corners.(k + 1) <= r.radii.(k) || along r k p >= 1.
  then passed r (k + 1) p
  else k

let rec ahead r k (from : Leg.point) left =
  let b = r.corners.(k + 1) in
  let d = Walk_reads.distance from b in
  if d >= left || k + 1 >= points r then
    if d = 0. then b
    else
      let t = Float.min 1. (left /. d) in
      {
        x = from.x +. (t *. (b.x -. from.x));
        y = from.y +. (t *. (b.y -. from.y));
      }
  else ahead r (k + 1) b (left -. d)

(* The pursuit point: [lookahead_ms] of travel along the route from [p]'s
   foot on segment [k]. *)
let pursuit r ~physics k p =
  ahead r k
    (on_segment r k (along r k p))
    (Dead_reckoning.hold_px physics ~hold_ms:lookahead_ms)

let length_px r k (p : Leg.point) =
  let rec go k from acc =
    if k >= points r then acc
    else
      let b = r.corners.(k + 1) in
      go (k + 1) b (acc +. Walk_reads.distance from b)
  in
  go k p 0.

(* The ride along the route from [from]: from its nearest segment, each
   read's pursuit point until past the last point. *)
let course ~physics ~prev ~from waypoints : Steer_ride.course =
  let r = route ~physics ~prev waypoints in
  let start = nearest_segment r from in
  let steer_at ~passed:k p =
    let k = passed r k p in
    if k >= points r then None else Some (k, pursuit r ~physics k p)
  in
  { start; length_px = length_px r start from; steer_at }

let start_heading ~physics ~prev ~from waypoints =
  let r = route ~physics ~prev waypoints in
  Leg.bearing from (pursuit r ~physics (nearest_segment r from) from)

let dashing w ~(course : Steer_ride.course) =
  w.by = Stick_walk.Move_method.Ride_dash
  ||
  match w.rider.dash_from_px with
  | Some d -> course.length_px >= d
  | None -> false

(* The held walk ({!Map_walk}) to the next point, then the ride goes on. *)
let held w ~from ~prev points =
  match points with
  | [] -> Ok (from, false, 0)
  | (p : Leg.waypoint) :: _ ->
      let* pos, stopped, reckoned =
        Map_walk.walk_waypoints ~confirm:w.confirm w.map ~name:w.name ~by:w.by
          ~from ~prev:(Some prev) [ p ]
      in
      Ok (Option.join pos, stopped, reckoned)

let pin_before ~prev run passed =
  if passed = 0 then prev
  else last_pin ~prev (List.filteri (fun i _ -> i < passed) run)

let rec go w ~prev ~pos ~resumes points =
  match (points, pos) with
  | [], _ -> Ok (Some pos, false, 0)
  | (p : Leg.waypoint) :: rest, None -> (
      let* pos, stopped, reckoned = held w ~from:None ~prev points in
      match stopped with
      | true -> Ok (Some pos, true, reckoned)
      | false -> go w ~prev:p.pin ~pos ~resumes rest)
  | _, Some from ->
      let run, rest = split_run w.confirm points in
      let dash =
        dashing w ~course:(course ~physics:w.physics ~prev ~from run)
      in
      let physics = if dash then Map_walk.dash_physics else w.physics in
      (* Its pursuit point [lookahead_ms] ahead at the speed it rides. *)
      let course = course ~physics ~prev ~from run in
      let heading = start_heading ~physics ~prev ~from run in
      let* () =
        if Steer_ride.needs_turn w.rider.steps ~heading then
          Map_walk.face w.map ~heading_deg:heading
        else Ok ()
      in
      let* ending = Steer_ride.ride w.rider.steps ~physics ~dash ~from course in
      after_ride w ~prev ~physics ~resumes run rest ending

and after_ride w ~prev ~physics ~resumes run rest = function
  | Steer_ride.Arrived p -> settle w ~prev ~resumes run rest p
  | Interrupted { at; passed } ->
      let prev = pin_before ~prev run passed in
      resume w ~prev ~resumes at (drop passed run @ rest)
  | Lost { from; heading; ridden_ms; passed } -> (
      let prev = pin_before ~prev run passed in
      let points = drop passed run @ rest in
      let* pos, _ =
        Dead_reckoning.read_or_reckon (reads w) physics ~from:(Some from)
          ~heading ~hold_ms:ridden_ms ~reckoned:0
      in
      let* pos, stopped, reckoned = held w ~from:pos ~prev points in
      match (stopped, points) with
      | true, _ | _, [] -> Ok (Some pos, stopped, reckoned)
      | false, (p : Leg.waypoint) :: rest -> go w ~prev:p.pin ~pos ~resumes rest
      )

(* The run's last point settled held: its arrival check or confirm. *)
and settle w ~prev ~resumes run rest p =
  let before = List.filteri (fun i _ -> i < List.length run - 1) run in
  let prev = last_pin ~prev before in
  let last = drop (List.length run - 1) run in
  let* pos, stopped, reckoned = held w ~from:(Some p) ~prev last in
  if stopped || rest = [] then Ok (Some pos, stopped, reckoned)
  else go w ~prev:(last_pin ~prev last) ~pos ~resumes rest

(* After the overworld went: a talk or a battle ends the walk; after a wild
   battle the ride resumes from the route's nearest segment. *)
and resume w ~prev ~resumes at points =
  let* intr = w.map.check_interrupt () in
  match (intr, points) with
  | (Talk_started | Battle_started), _ -> Ok (Some (Some at), true, 0)
  | _, [] -> Ok (Some (Some at), false, 0)
  | _, p :: _ when resumes >= Map_walk.max_resumes ->
      Error (Map_walk_failure.interrupted ~name:w.name p ~resumes)
  | Battle_over, _ ->
      let* pos, _ =
        Dead_reckoning.after_battle (reads w) w.physics ~from:(Some at)
          ~heading:0. ~hold_ms:0 ~reckoned:0
      in
      go w ~prev ~pos ~resumes:(resumes + 1) points
  | Continue, _ -> go w ~prev ~pos:(Some at) ~resumes:(resumes + 1) points

(* The walk's first read: the plan's start, else read near the first point. *)
let first_read w ~start (p : Leg.waypoint) =
  match start with
  | Some s -> Walk_reads.start_at (reads w) s
  | None -> Walk_reads.start_read (reads w) p ~last:None

let walk w ~start waypoints =
  match waypoints with
  | [] -> Ok (None, false, 0)
  | (p : Leg.waypoint) :: _ ->
      let* first = first_read w ~start p in
      go w
        ~prev:(Option.value first ~default:p.pin)
        ~pos:first ~resumes:0 waypoints

let walk_route ?start ?(confirm = []) map rider ~name ~by waypoints =
  let* physics = Map_walk.checked_physics by in
  let* walked =
    walk { map; rider; name; by; confirm; physics } ~start waypoints
  in
  Arrival_check.at_walk_end ~name waypoints walked
