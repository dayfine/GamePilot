open OUnit2
open Matchers
open Sv_ground_shape

let turns = List.init 25 (fun i -> (float_of_int i *. 5.) -. 60. +. 1.)
let distances = List.init 24 (fun i -> (float_of_int i *. 0.15) +. 0.075)

let point rise_of turn far : Ground_points.point =
  let turned = turn *. Float.pi /. 180. in
  {
    right = far *. sin turned;
    ahead = far *. cos turned;
    rise = rise_of turn far;
  }

let left_of rise_of =
  List.concat_map (fun turn -> List.map (point rise_of turn) distances) turns
  |> Shared_rise.taken_out
  |> List.map (fun (p : Ground_points.point) -> p.rise)

let climbing slope far = Float.max 0. (slope *. (far -. 1.))
let is_about v = float_equal ~epsilon:0.01 v

let test_climbs_alike _ =
  assert_that (left_of (fun _ far -> climbing 0.5 far)) (each (is_about 0.))

(* A rock over ten of the 25 ways. *)
let test_rock_stays _ =
  let rock turn far = if turn < -10. && far > 1.5 then 0.6 else 0. in
  let rises turn far = climbing 0.5 far +. rock turn far in
  let standing = List.filter (fun rise -> rise > 0.3) (left_of rises) in
  assert_that standing (all_of [ size_is 140; each (is_about 0.6) ])

let test_wall_stays _ =
  let wall _ far = if far > 1.5 then 1. else 0. in
  let highest = List.fold_left Float.max 0. (left_of wall) in
  assert_that highest (is_about 0.91)

let test_falling_ground _ =
  let falling _ far = -0.2 *. far in
  assert_that
    (List.fold_left Float.min 0. (left_of falling))
    (is_about (-0.705))

let suite =
  "the rise all ways share"
  >::: [
         "ground that climbs alike is level" >:: test_climbs_alike;
         "a rock keeps its height" >:: test_rock_stays;
         "a wall all round is no climb" >:: test_wall_stays;
         "ground that falls stays as it is" >:: test_falling_ground;
       ]

let () = run_test_tt_main suite
