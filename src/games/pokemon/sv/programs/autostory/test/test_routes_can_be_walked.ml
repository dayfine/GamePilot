(* The ways over every route under ../routes, planned as a walk plans them, on
   the ground the route names under ../grounds: from its line there is a way
   nearly everywhere, and it stays near the line. A rock or drop missing from a
   ground file is seen only where a way then leaves the line. *)

open OUnit2
open Matchers
module Route = Sv_rules.Goal_route
module Decode = Sv_plan_format.Goal_route_decode
module Progress = Sv_place.Route_progress
module Clear_legs = Sv_ways.Clear_legs

(* Seconds of running, as every length here. *)
let step = 0.2
let longest_without_a_way = 1.
let farthest_off_the_line = 1.2

let json folder name =
  Yojson.Safe.from_file (Printf.sprintf "../%s/%s.json" folder name)

let route name =
  let where = name ^ ": " in
  let ground name = Decode.ground ~where (json "grounds" name) in
  match Decode.route ~where ~ground (json "routes" name) with
  | Ok route -> route
  | Error e -> assert_failure e

let names =
  Sys.readdir "../routes" |> Array.to_list
  |> List.map Filename.remove_extension
  |> List.sort compare

let rec stretches = function
  | a :: (b :: _ as rest) -> (a, b) :: stretches rest
  | [ _ ] | [] -> []

let between (a : Route.point) (b : Route.point) share : Route.point =
  { x = a.x +. (share *. (b.x -. a.x)); y = a.y +. (share *. (b.y -. a.y)) }

(* Spots [step] apart from [a] to [b]. *)
let spots ((a : Route.point), (b : Route.point)) =
  let length = Route.distance a b in
  List.init
    (int_of_float (length /. step))
    (fun i : Sv_motion.Goal_walk.pose ->
      let on = between a b (float_of_int i *. step /. length) in
      { x = on.x; y = on.y; heading = Route.bearing a b })

let off_stretch (p : Route.point) (a, b) =
  List.init 101 (fun i ->
      Route.distance p (between a b (float_of_int i /. 100.)))
  |> List.fold_left Float.min infinity

let off_line line p =
  List.fold_left
    (fun least s -> Float.min least (off_stretch p s))
    infinity (stretches line)

let farthest line points =
  stretches points
  |> List.concat_map (fun (a, b) ->
         List.init 11 (fun i -> between a b (float_of_int i /. 10.)))
  |> List.fold_left (fun most p -> Float.max most (off_line line p)) 0.

type seen = {
  without : float;  (** the way run since the last spot with a way *)
  longest : float;
  off : float;
}

(* The walk along the route's line, asking for a way at every spot. *)
let walked (route : Route.t) =
  let places = Route.places route in
  let from : Route.point = { x = route.from.x; y = route.from.y } in
  let line = from :: places in
  let area : Clear_legs.area =
    { ground = Sv_ways.Ground_room.known route.hazards; line = places }
  in
  let runs =
    Sv_ways.Path_sticks.runs Sv_motion.Motion.on_foot ~before:(0., 1.)
  in
  let at (progress, seen) (pose : Sv_motion.Goal_walk.pose) =
    let progress = Progress.moved progress pose in
    match Clear_legs.through area ~runs pose (Progress.left progress) with
    | None ->
        let without = seen.without +. step in
        let longest = Float.max seen.longest without in
        (progress, { seen with without; longest })
    | Some way ->
        let points = ({ x = pose.x; y = pose.y } : Route.point) :: way.points in
        let off = Float.max seen.off (farthest line points) in
        (progress, { seen with without = 0.; off })
  in
  List.concat_map spots (stretches line)
  |> List.fold_left at
       (Progress.start ~from places, { without = 0.; longest = 0.; off = 0. })
  |> snd

let can_be_walked name _ =
  assert_that
    (walked (route name))
    (all_of
       [
         field
           (fun s -> s.longest)
           (le (module Float_ord) longest_without_a_way);
         field (fun s -> s.off) (le (module Float_ord) farthest_off_the_line);
       ])

let () =
  run_test_tt_main
    ("Routes can be walked" >::: List.map (fun n -> n >:: can_be_walked n) names)
