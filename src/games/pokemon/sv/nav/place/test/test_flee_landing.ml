(* Where a flee sets the player down (Sv_place.Flee_landing). *)
open OUnit2
open Matchers

type pose = Sv_motion.Goal_walk.pose = { x : float; y : float; heading : float }
[@@deriving test_matcher, show]

let landing ~heading =
  Sv_place.Flee_landing.counted { x = 10.; y = 20.; heading }

let at x y heading =
  let near = float_equal ~epsilon:0.01 in
  match_pose ~x:(near x) ~y:(near y) ~heading:(near heading)

let test_behind_and_to_the_right _ =
  assert_that (landing ~heading:0.) (at 11.2 16.7 0.);
  assert_that (landing ~heading:90.) (at 6.7 18.8 90.)

let () =
  run_test_tt_main
    ("flee landing"
    >::: [ "behind and to the right" >:: test_behind_and_to_the_right ])
