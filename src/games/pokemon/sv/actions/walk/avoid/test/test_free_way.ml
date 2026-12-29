(* Sv_avoid.Free_way: the way a turn runs, on a straight line with made-up room
   beside it. *)
open OUnit2
open Matchers
module Way = Sv_avoid.Free_way
module Pose = Sv_motion.Walk_pose
module Path = Sv_motion.Recorded_path

let straight = Pose.on_path (Path.straight ~length:20.)

(* The walk this far right of its line, facing along it. *)
let beside across = Pose.now_at straight { x = across; y = 0.; heading = 0. }
let near v = float_equal ~epsilon:0.01 v

let room left right (r : Way.room) =
  pair (near left) (near right) (r.left, r.right)

let open_ground : Way.look = { left_blocked = false; right_blocked = false }
let blocked_left = { open_ground with left_blocked = true }

(* Measured room counts to the player's side; nothing known leaves 0.7. *)
let room_of_each_side _ =
  let measured : Way.measured = { left_room = None; right_room = Some 1. } in
  assert_that (Way.seen_room Way.not_measured open_ground) (room 0.7 0.7);
  assert_that (Way.seen_room Way.not_measured blocked_left) (room 0.1 0.7);
  assert_that (Way.seen_room measured blocked_left) (room 0.1 0.9);
  assert_that
    (Way.seen_room { measured with left_room = Some 2. } blocked_left)
    (room 1.9 0.9);
  assert_that
    (Way.seen_room { measured with right_room = Some 0.05 } open_ground)
    (room 0.7 0.)

let none_toward_an_edge _ =
  let measured : Way.measured = { left_room = None; right_room = Some 1. } in
  let beside left right =
    Way.seen_room (Way.within measured { left; right }) open_ground
  in
  assert_that (beside None None) (room 0.7 0.9);
  assert_that (beside (Some Drop) None) (room 0. 0.9);
  assert_that (beside None (Some River)) (room 0.7 0.);
  assert_that (beside (Some Wall) (Some Fence)) (room 0.7 0.9)

let way pose : Way.t = { pose; room = { left = 0.5; right = 0.5 } }

(* At 30 degrees 0.5 to the side takes a second; then on beside the line. *)
let a_turn_ends_at_the_edge _ =
  let way = way straight in
  assert_that (Way.turn way 30. ~after:0.9) (near 30.);
  assert_that (Way.turn way 30. ~after:1.1) (near 0.);
  assert_that (Way.turn way (-30.) ~after:1.1) (near 0.);
  assert_that (Way.place way 30. ~after:2.) (pair (near 1.87) (near 0.5));
  assert_that (Way.place way (-30.) ~after:2.) (pair (near 1.87) (near (-0.5)))

let back_in_from_past_the_edge _ =
  assert_that (Way.turn (way (beside 0.7)) 30. ~after:0.) (near (-10.));
  assert_that (Way.turn (way (beside 0.7)) (-30.) ~after:0.) (near (-30.));
  assert_that (Way.turn (way (beside (-0.7))) (-30.) ~after:0.) (near 10.);
  assert_that (Way.along_edge (way (beside 0.7)) 0.) (near 0.);
  assert_that (Way.along_edge (way (beside (-0.7))) 0.) (near 0.)

(* From past the right edge across the line: 2.4 s to the left one, and from
   there along the line, not further out. *)
let across_from_past_the_other_edge _ =
  let from_right = way (beside 0.7) and from_left = way (beside (-0.7)) in
  assert_that (Way.turn from_right (-30.) ~after:2.3) (near (-30.));
  assert_that (Way.turn from_right (-30.) ~after:2.5) (near 0.);
  assert_that (Way.turn from_left 30. ~after:2.5) (near 0.);
  assert_that
    (Way.place from_right (-30.) ~after:3.)
    (pair (near 2.68) (near (-0.5)))

(* The stick runs 20 degrees right of the line: turned 30 more, 0.5 to the side
   takes 0.65 s, and along the line is 20 back. *)
let from_a_stick_off_the_line _ =
  let way = way (Pose.now_at straight { x = 0.; y = 0.; heading = 20. }) in
  assert_that (Way.turn way 30. ~after:0.6) (near 30.);
  assert_that (Way.turn way 30. ~after:0.7) (near (-20.));
  assert_that (Way.place way 30. ~after:1.) (pair (near 0.77) (near 0.5))

let on_a_line_across _ =
  let across = Path.of_points [ (0., 0.); (0., 20.) ] in
  let from : Sv_motion.Goal_walk.pose = { x = 0.; y = -0.2; heading = 90. } in
  let way = way (Pose.on_path ~from across) in
  assert_that (Way.turn way 30. ~after:0.5) (near 30.);
  assert_that (Way.turn way 30. ~after:0.7) (near 0.);
  assert_that (Way.place way 30. ~after:2.) (pair (near (-0.5)) (near 1.92))

(* From a place on ahead, not from the walk; past the room only along it. *)
let on_from_a_place_beside_the_line _ =
  let from = Way.beside_line (way straight) in
  assert_that (from (1., 0.2) 30. ~after:2.) (pair (near 2.92) (near 0.5));
  assert_that (from (0., 0.7) 30. ~after:1.) (pair (near 1.) (near 0.7))

(* The walk 3 along each line, the second one across the plane. *)
let places_beside_the_line_on_the_plane _ =
  let on_plane path from =
    let pose = Pose.on_path ~from path in
    Way.on_plane (way pose) (1., 0.5)
  in
  let across = Path.of_points [ (0., 0.); (0., 20.) ] in
  assert_that
    (on_plane (Path.straight ~length:20.) { x = 0.2; y = 3.; heading = 0. })
    (pair (near 4.) (near 0.5));
  assert_that
    (on_plane across { x = 3.; y = 0.2; heading = 90. })
    (pair (near (-0.5)) (near 4.))

(* The line bends right 5 along it; the walk is 4 along. *)
let past_a_bend_beside_the_line_there _ =
  let bent = Path.of_points [ (0., 0.); (5., 0.); (5., 5.) ] in
  let way = way (Pose.on_path ~from:{ x = 0.; y = 4.; heading = 0. } bent) in
  assert_that (Way.on_plane way (0.5, 0.5)) (pair (near 4.5) (near 0.5));
  assert_that (Way.on_plane way (2., 0.5)) (pair (near 4.5) (near 1.))

let at_the_edge_until_clearly_inside _ =
  let at_edge across ~was =
    Way.at_edge (way (beside across)) 30. ~after:0.2 ~was
  in
  let is want = equal_to ~printer:string_of_bool want in
  assert_that (at_edge 0.35 ~was:false) (is false);
  assert_that (at_edge 0.35 ~was:true) (is true);
  assert_that (at_edge 0.45 ~was:false) (is true);
  assert_that (at_edge 0.2 ~was:true) (is false);
  let left = Way.at_edge (way (beside (-0.35))) (-30.) ~after:0.2 in
  assert_that (left ~was:false) (is false);
  assert_that (left ~was:true) (is true);
  let along = Way.at_edge (way (beside (-0.7))) 0. ~after:0.2 ~was:true in
  assert_that along (is false)

let () =
  run_test_tt_main
    ("Sv_avoid.Free_way"
    >::: [
           "the room of each side" >:: room_of_each_side;
           "none toward an edge" >:: none_toward_an_edge;
           "a turn ends at the edge" >:: a_turn_ends_at_the_edge;
           "from a place beside the line" >:: on_from_a_place_beside_the_line;
           "on a line across" >:: on_a_line_across;
           "on the plane" >:: places_beside_the_line_on_the_plane;
           "past a bend" >:: past_a_bend_beside_the_line_there;
           "from a stick off the line" >:: from_a_stick_off_the_line;
           "back in from past the edge" >:: back_in_from_past_the_edge;
           "across from past the other edge" >:: across_from_past_the_other_edge;
           "at the edge until clearly inside"
           >:: at_the_edge_until_clearly_inside;
         ])
