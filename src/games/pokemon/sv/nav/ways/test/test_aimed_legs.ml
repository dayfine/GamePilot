(* The sticks through places with the left stick aimed at them while the camera
   turns after it (Sv_ways.Aimed_legs). *)
open OUnit2
open Matchers
module Legs = Sv_ways.Aimed_legs

let before = (0., 1.)
let start : Sv_motion.Goal_walk.pose = { x = 0.; y = 0.; heading = 0. }
let place x y : Sv_rules.Goal_route.point = { x; y }
let on_foot = Sv_motion.Motion.on_foot
let through = Legs.through on_foot ~before start

let ends_at ?(within = 0.31) x y =
  let near = float_equal ~epsilon:within in
  field
    (Sv_motion.Motion.(pose_after on_foot) ~before start)
    (all_of
       [
         field (fun (p : Sv_motion.Goal_walk.pose) -> p.x) (near x);
         field (fun (p : Sv_motion.Goal_walk.pose) -> p.y) (near y);
       ])

let runs moves =
  List.for_all
    (fun (m : Sv_rules.Walk_args.stick_move) -> Float.hypot m.x m.y > 0.9)
    moves

(* A part of the stick too small to count is left out, or made to count. *)
let test_the_stick _ =
  let aimed degrees (x, y) =
    assert_that
      (Sv_ways.Aimed_stick.toward degrees)
      (pair (float_equal ~epsilon:0.005 x) (float_equal ~epsilon:0.005 y))
  in
  aimed 0. (0., 1.);
  aimed 3. (0., 1.);
  aimed (-4.) (-0.11, 1.);
  aimed 30. (0.5, 0.866);
  aimed 90. (1., 0.);
  aimed 180. (0., -1.)

let test_a_place_ahead_is_run_to_straight _ =
  assert_that
    (through [ place 0. 4. ])
    (equal_to
       (Result.get_ok
          (Sv_ways.Walk_aim.through on_foot ~before start [ place 0. 4. ])))

let test_a_place_aside _ =
  assert_that
    (through [ place 1.5 0.5 ])
    (all_of [ ends_at 1.5 0.5; field runs (equal_to true) ])

(* Inside the circle of a turn on the run. *)
let test_a_place_behind _ =
  assert_that (through [ place 0.6 (-0.8) ]) (ends_at 0.6 (-0.8))

(* The error of each short hold of the turn would show at the far end. *)
let test_a_place_far_behind _ =
  assert_that (through [ place 0. (-40.) ]) (ends_at ~within:0.1 0. (-40.))

let rec take n = function
  | move :: rest when n > 0 -> move :: take (n - 1) rest
  | _ -> []

let passes x y =
  let near moves =
    let at = Sv_motion.Motion.pose_after on_foot ~before start moves in
    Float.hypot (at.x -. x) (at.y -. y) <= 0.31
  in
  field
    (fun moves -> List.exists near (List.mapi (fun i _ -> take i moves) moves))
    (equal_to true)

let test_two_places _ =
  assert_that
    (through [ place 1.5 0.5; place 1.5 4. ])
    (all_of [ passes 1.5 0.5; ends_at 1.5 4. ])

let () =
  run_test_tt_main
    ("aimed legs"
    >::: [
           "the stick" >:: test_the_stick;
           "ahead" >:: test_a_place_ahead_is_run_to_straight;
           "aside" >:: test_a_place_aside;
           "behind" >:: test_a_place_behind;
           "far behind" >:: test_a_place_far_behind;
           "two" >:: test_two_places;
         ])
