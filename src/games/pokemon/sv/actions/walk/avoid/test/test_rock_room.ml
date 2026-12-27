(* Sv_avoid.Rock_room: the room a straight way leaves to points of a rock. *)
open OUnit2
open Matchers
module Rock_room = Sv_avoid.Rock_room

let near v = float_equal ~epsilon:1e-6 v

(* Straight on from the plane's origin. *)
let straight_on after = (after, 0.)

let what_a_place_needs _ =
  let at = Rock_room.at [ (1., 0.); (5., 5.) ] in
  assert_that (at (0., 0.)) (near 0.8);
  assert_that (at (0.88, 0.)) (near (-0.08));
  assert_that (at (0.95, 0.)) (near (-2.15));
  assert_that (Rock_room.at [] (0., 0.)) (equal_to Float.infinity)

let the_least_along_a_way _ =
  let along points = Rock_room.along points straight_on in
  assert_that (along [ (1., 0.5) ]) (near 0.3);
  assert_that (along [ (1., 0.5); (0.5, -0.4) ]) (near 0.2);
  assert_that (along [ (1., 0.) ]) (near (-2.2));
  assert_that (along []) (equal_to Float.infinity)

let only_so_far _ =
  let ahead = [ (3., 0.) ] in
  assert_that (Rock_room.along ahead straight_on) (near 1.3);
  assert_that (Rock_room.along ~horizon:2.5 ahead straight_on) (near 0.3);
  assert_that (Rock_room.along ~horizon:0.3 ahead straight_on) (near 2.5)

(* What the walk stands at does not count on a way that leaves it; the rest
   does. *)
let away_from_where_it_stands _ =
  let along points = Rock_room.along points straight_on in
  assert_that (along [ (-0.05, 0.) ]) (equal_to Float.infinity);
  assert_that (along [ (-0.05, 0.); (1., 0.5) ]) (near 0.3)

let () =
  run_test_tt_main
    ("Sv_avoid.Rock_room"
    >::: [
           "what a place needs" >:: what_a_place_needs;
           "the least along a way" >:: the_least_along_a_way;
           "only so far" >:: only_so_far;
           "away from where it stands" >:: away_from_where_it_stands;
         ])
