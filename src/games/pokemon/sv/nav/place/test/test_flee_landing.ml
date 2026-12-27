(* Where a flee sets the player down (Sv_place.Flee_landing). *)
open OUnit2
open Matchers

type pose = Sv_motion.Goal_walk.pose = { x : float; y : float; heading : float }
[@@deriving test_matcher, show]

module Landing = Sv_place.Flee_landing

let let_go heading : pose = { x = 10.; y = 20.; heading }
let landing ~heading = (Landing.counted (let_go heading)).place
let shown x heading : pose = { x; y = 18.; heading }

let at x y heading =
  let near = float_equal ~epsilon:0.01 in
  match_pose ~x:(near x) ~y:(near y) ~heading:(near heading)

let test_behind_and_to_the_right _ =
  assert_that (landing ~heading:0.) (at 11.2 16.7 0.);
  assert_that (landing ~heading:90.) (at 6.7 18.8 90.)

(* The battle's camera shows the player beside where they stand after it. *)
let test_beside_the_battle_place _ =
  let seen = Landing.seen ~count:(let_go 0.) (shown 8. 0.) in
  assert_that seen.place (equal_to (shown 8. 0.));
  assert_that seen.off.usually (each (gt (module Float_ord) 0.5))

let test_a_place_far_from_the_count _ =
  let count = let_go 0. in
  let counted = equal_to (Landing.counted count) in
  assert_that (Landing.seen ~count (shown 22. 0.)) counted;
  assert_that (Landing.seen ~count (shown 10. 90.)) counted

let test_which_first_place_can_be_right _ =
  let due = let_go 0. in
  assert_that (Landing.may_be due (shown 8.5 7.)) (equal_to true);
  assert_that (Landing.may_be due (shown 7. 0.)) (equal_to false);
  assert_that (Landing.may_be due (shown 10. 9.)) (equal_to false)

let () =
  run_test_tt_main
    ("flee landing"
    >::: [
           "behind and to the right" >:: test_behind_and_to_the_right;
           "the battle's place" >:: test_beside_the_battle_place;
           "far from the count" >:: test_a_place_far_from_the_count;
           "the first place" >:: test_which_first_place_can_be_right;
         ])
