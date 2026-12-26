(* The sticks through places with the left stick aimed at them while the camera
   turns after it (Sv_nav.Aimed_legs). *)
open OUnit2
open Matchers
module Legs = Sv_nav.Aimed_legs

let before = (0., 1.)
let start : Sv_nav.Goal_walk.pose = { x = 0.; y = 0.; heading = 0. }
let place x y : Sv_rules.Goal_route.point = { x; y }
let through = Legs.through ~before start
let near = float_equal ~epsilon:0.4

let ends_at x y =
  field
    (Sv_nav.Stick_motion.after ~before start)
    (all_of
       [
         field (fun (p : Sv_nav.Goal_walk.pose) -> p.x) (near x);
         field (fun (p : Sv_nav.Goal_walk.pose) -> p.y) (near y);
       ])

let runs moves =
  List.for_all
    (fun (m : Sv_rules.Walk_args.stick_move) -> Float.hypot m.x m.y > 0.9)
    moves

let test_a_place_ahead_is_run_to_straight _ =
  assert_that
    (through [ place 0. 4. ])
    (equal_to
       (Result.get_ok (Sv_nav.Walk_aim.through ~before start [ place 0. 4. ])))

let test_a_place_aside _ =
  assert_that
    (through [ place 1.5 0.5 ])
    (all_of [ ends_at 1.5 0.5; field runs (equal_to true) ])

(* Inside the circle of a turn on the run. *)
let test_a_place_behind _ =
  assert_that (through [ place 0.6 (-0.8) ]) (ends_at 0.6 (-0.8))

let test_two_places _ =
  assert_that (through [ place 1.5 0.5; place 1.5 4. ]) (ends_at 1.5 4.)

let () =
  run_test_tt_main
    ("aimed legs"
    >::: [
           "ahead" >:: test_a_place_ahead_is_run_to_straight;
           "aside" >:: test_a_place_aside;
           "behind" >:: test_a_place_behind;
           "two" >:: test_two_places;
         ])
