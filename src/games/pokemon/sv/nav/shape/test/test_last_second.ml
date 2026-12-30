open OUnit2
open Matchers
open Sv_ground_shape
open Made_up_scene

(* The camera goes round a circle, turning right this much each 200 ms. *)
let turn = 0.05

(* The player this many steps before the last picture. *)
let stand_before steps =
  let heading = -.turn *. steps and circle = ran /. turn in
  {
    straight with
    right = circle *. (1. -. cos heading);
    ahead = circle *. sin heading;
    heading;
  }

(* A narrow rock, by where it stands from the player in the last picture. *)
let rock_right = -0.4
let rock_ahead = 1.4
let half = 0.25

let rock_before ms =
  let player = stand_before (ms /. dt_ms) in
  let right = rock_right -. player.right
  and ahead = rock_ahead -. player.ahead in
  let c = cos player.heading and s = sin player.heading in
  let middle = (right *. c) -. (ahead *. s) in
  {
    from = middle -. half;
    until = middle +. half;
    ahead = (right *. s) +. (ahead *. c);
  }

let camera : Ground_points.camera = { behind; height }

(* Looks whose newer pictures were taken this long before the last one. *)
let points_of agos =
  let look ago =
    shifts ~older:(stand_before 1.) ~t_ms:(5000. -. ago) [ rock_before ago ]
  in
  List.filter_map (fun ago -> Seen_points.read (look ago)) agos
  |> List.fold_left
       (Last_second.add ~camera_at:(fun _ -> camera))
       Last_second.nothing
  |> Last_second.points

let rock points =
  List.filter
    (fun (p : Ground_points.point) ->
      p.rise > 0.3 && p.ahead < 1.8 && Float.abs p.right < 1.)
    points

let mean of_point points =
  List.fold_left (fun sum p -> sum +. of_point p) 0. points
  /. float_of_int (List.length points)

let right_of points = mean (fun (p : Ground_points.point) -> p.right) points
let ahead_of points = mean (fun (p : Ground_points.point) -> p.ahead) points

(* The rock of the older look alone, as the newest picture has it. *)
let of_older agos =
  let newest = rock (points_of [ 0. ]) in
  List.filter (fun p -> not (List.mem p newest)) (rock (points_of agos))

let test_looks_in_a_row _ =
  let older = of_older [ 200.; 0. ] in
  assert_that (right_of older) (float_equal ~epsilon:0.06 rock_right);
  assert_that (ahead_of older) (float_equal ~epsilon:0.06 rock_ahead)

let test_over_a_gap _ =
  let older = of_older [ 600.; 0. ] in
  assert_that (right_of older) (float_equal ~epsilon:0.06 rock_right);
  assert_that (ahead_of older) (float_equal ~epsilon:0.06 rock_ahead)

let test_starts_afresh _ =
  assert_that (of_older [ 720.; 0. ]) is_empty;
  assert_that (of_older [ 690.; 0. ]) (not_ is_empty)

let suite =
  "the last second"
  >::: [
         "looks in a row show a rock in one place" >:: test_looks_in_a_row;
         "so do looks with a gap between" >:: test_over_a_gap;
         "a gap too long starts afresh" >:: test_starts_afresh;
       ]

let () = run_test_tt_main suite
