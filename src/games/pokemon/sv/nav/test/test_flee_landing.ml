(* Where a flee sets the player down (Sv_nav.Flee_landing). *)
open OUnit2
open Matchers

let landing ~heading = Sv_nav.Flee_landing.counted { x = 10.; y = 20.; heading }

let at x y heading =
  all_of
    [
      field (fun p -> p.Sv_nav.Goal_walk.x) (float_equal ~epsilon:0.01 x);
      field (fun p -> p.Sv_nav.Goal_walk.y) (float_equal ~epsilon:0.01 y);
      field (fun p -> p.Sv_nav.Goal_walk.heading) (float_equal heading);
    ]

let test_behind_and_to_the_right _ =
  assert_that (landing ~heading:0.) (at 11.2 16.7 0.);
  assert_that (landing ~heading:90.) (at 6.7 18.8 90.)

let () =
  run_test_tt_main
    ("flee landing"
    >::: [ "behind and to the right" >:: test_behind_and_to_the_right ])
