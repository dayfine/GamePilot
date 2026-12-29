(* Sv_walk_live.Landmark_sight: a box of the 1920 pixels wide picture as
   directions on the ground. The picture's focal length is 1260 pixels. *)

open OUnit2
open Matchers
module Sight = Sv_walk_live.Landmark_sight

let box x w : Switch.Native_box.t = { x; y = 300; w; h = 200 }
let sight ~camera box = Sight.of_box ~camera ~at_ms:400. box
let near = float_equal ~epsilon:0.05

let spans left right (seen : Sight.t) =
  assert_that seen.left (near left);
  assert_that seen.right (near right);
  assert_that seen.at_ms (float_equal ~epsilon:0. 400.)

let test_the_edges_of_the_box _ =
  spans (-45.) 0. (sight ~camera:0. (box (-300) 1260));
  spans 0. 45. (sight ~camera:0. (box 960 1260));
  spans 30. 75. (sight ~camera:30. (box 960 1260))

let test_over_the_half_turn _ =
  let behind = sight ~camera:170. (box 960 1260) in
  spans 170. (-145.) behind;
  assert_that (Sight.middle behind) (near (-167.5))

let test_the_middle _ =
  assert_that (Sight.middle (sight ~camera:0. (box 960 1260))) (near 22.5);
  assert_that (Sight.middle (sight ~camera:(-60.) (box 960 0))) (near (-60.))

let () =
  run_test_tt_main
    ("where a landmark lies"
    >::: [
           "the edges of the box" >:: test_the_edges_of_the_box;
           "over the half turn" >:: test_over_the_half_turn;
           "the middle" >:: test_the_middle;
         ])
