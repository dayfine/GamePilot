(* Sv_walk.Free_way: the way a turn runs, on a straight line with made-up room
   beside it. *)
open OUnit2
open Matchers
module Way = Sv_walk.Free_way
module Pose = Sv_nav.Walk_pose
module Path = Sv_nav.Recorded_path

let straight = Pose.on_path (Path.straight ~length:20.)

(* The walk this far right of its line, facing along it. *)
let beside across =
  Pose.moved straight ~stick:(1., 0.) ~dt_ms:(1000. *. across) ~deg:0.
  |> Pose.moved ~dt_ms:0. ~deg:0.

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
    (room 1.9 0.9)

let way pose : Way.t = { pose; room = { left = 0.5; right = 0.5 } }

(* At 30 degrees 0.5 to the side takes a second; then on beside the line. *)
let a_turn_ends_at_the_edge _ =
  let way = way straight in
  assert_that (Way.turn way 30. ~after:0.9) (near 30.);
  assert_that (Way.turn way 30. ~after:1.1) (near 0.);
  assert_that (Way.place way 30. ~after:2.) (pair (near 1.87) (near 0.5))

let back_in_from_past_the_edge _ =
  assert_that (Way.turn (way (beside 0.7)) 30. ~after:0.) (near (-10.));
  assert_that (Way.turn (way (beside 0.7)) (-30.) ~after:0.) (near (-30.))

let at_the_edge_until_clearly_inside _ =
  let at_edge across ~was =
    Way.at_edge (way (beside across)) 30. ~after:0.2 ~was
  in
  let is want = equal_to ~printer:string_of_bool want in
  assert_that (at_edge 0.35 ~was:false) (is false);
  assert_that (at_edge 0.35 ~was:true) (is true);
  assert_that (at_edge 0.45 ~was:false) (is true);
  assert_that (at_edge 0.2 ~was:true) (is false)

let () =
  run_test_tt_main
    ("Sv_walk.Free_way"
    >::: [
           "the room of each side" >:: room_of_each_side;
           "a turn ends at the edge" >:: a_turn_ends_at_the_edge;
           "back in from past the edge" >:: back_in_from_past_the_edge;
           "at the edge until clearly inside"
           >:: at_the_edge_until_clearly_inside;
         ])
