(* Where a way worked out now begins (Sv_dodging.Way_start), on made-up sticks. *)
open OUnit2
open Matchers
open Made_up_walk
module Start = Sv_dodging.Way_start

type pose = Sv_motion.Goal_walk.pose = { x : float; y : float; heading : float }
[@@deriving show]

type start = Start.t = { at_ms : float; pose : pose; before : float * float }
[@@deriving test_matcher, show]

let is want = equal_to ~printer:string_of_bool want

let straight moves ~from_ms ~to_ms =
  let sticks = Estimate.sticks (sent moves standing) in
  Start.straight_from sticks ~from_ms ~to_ms

let begins_at want = is_some_and (float_equal want)

let at_once_with_the_camera_still _ =
  let still ~to_ms = straight [ ahead 9_000 ] ~from_ms:2_000. ~to_ms in
  assert_that (still ~to_ms:5_000.) (begins_at 2_000.);
  assert_that (still ~to_ms:2_001.) (begins_at 2_000.)

let none_in_no_time _ =
  let still ~to_ms = straight [ ahead 9_000 ] ~from_ms:2_000. ~to_ms in
  assert_that (still ~to_ms:2_000.) is_none;
  assert_that (still ~to_ms:1_900.) is_none

(* From 1.5 to 2 s to the left, to 2.3 up. *)
let turns =
  [ ahead 500; ahead ~camera:(-0.5, 0.) 500; ahead ~camera:(0., 0.5) 300 ]

let after_every_push_under_way _ =
  let from from_ms =
    straight (turns @ [ ahead 9_000 ]) ~from_ms ~to_ms:5_000.
  in
  assert_that (from 1_600.) (begins_at 2_300.);
  assert_that (from 2_200.) (begins_at 2_300.);
  assert_that (from 2_300.) (begins_at 2_300.)

(* The push is still to come: the way takes its place. *)
let not_after_a_later_push _ =
  assert_that (straight turns ~from_ms:1_200. ~to_ms:5_000.) (begins_at 1_200.)

let a_push_that_ends_the_sticks _ =
  assert_that (straight turns ~from_ms:1_600. ~to_ms:5_000.) (begins_at 2_300.)

let none_while_the_camera_turns _ =
  assert_that
    (straight (turns @ [ ahead 9_000 ]) ~from_ms:1_600. ~to_ms:2_300.)
    is_none;
  assert_that
    (straight (turns @ [ ahead 9_000 ]) ~from_ms:1_600. ~to_ms:2_301.)
    (begins_at 2_300.)

let once_the_sticks_ran_out _ =
  assert_that (straight turns ~from_ms:3_000. ~to_ms:5_000.) (begins_at 3_000.)

let none_with_nothing_sent _ =
  let sticks = Estimate.sticks standing in
  assert_that (Start.straight_from sticks ~from_ms:1_000. ~to_ms:5_000.) is_none

(* The stick would go to the side at 2 s, as the camera's push ends: the way
   that begins then takes its place. *)
let from_where_the_player_is_by_then _ =
  let aside = { (ahead 9_000) with x = 1.; y = 0. } in
  let estimate =
    sent [ ahead 800; ahead ~camera:(0.5, 0.) 200; aside ] standing
  in
  let find ~until_ms = Start.find estimate ~from_ms:1_900. ~until_ms in
  assert_that (find ~until_ms:1_950.) is_none;
  assert_that (find ~until_ms:3_000.)
    (is_some_and
       (match_start ~at_ms:(float_equal 2_000.)
          ~pose:
            (equal_to ~printer:show_pose (Estimate.at estimate ~t_ms:2_000.))
          ~before:(equal_to ~printer:[%show: float * float] (0., 1.))))

(* At 2 s the player is there; a second later nowhere near. *)
let holds_near_where_the_player_is_by_then _ =
  let estimate = sent [ ahead 9_000 ] standing in
  let there = Estimate.at estimate ~t_ms:2_000. in
  let holds ?(at_ms = 2_000.) x y =
    Start.holds estimate ~at_ms
      { x = there.x +. x; y = there.y +. y; heading = 90. }
  in
  let near = [ (0., 0.); (0.24, 0.); (-0.24, 0.); (0., 0.24); (0., -0.24) ]
  and off = [ (0.26, 0.); (-0.26, 0.); (0., 0.26); (0., -0.26); (0.2, 0.2) ] in
  assert_that (List.map (fun (x, y) -> holds x y) near) (each (is true));
  assert_that (List.map (fun (x, y) -> holds x y) off) (each (is false));
  assert_that (holds ~at_ms:3_000. 0. 0.) (is false)

let () =
  run_test_tt_main
    ("way start"
    >::: [
           "at once with the camera still" >:: at_once_with_the_camera_still;
           "after every push under way" >:: after_every_push_under_way;
           "not after a later push" >:: not_after_a_later_push;
           "a push that ends the sticks" >:: a_push_that_ends_the_sticks;
           "once the sticks ran out" >:: once_the_sticks_ran_out;
           "none in no time" >:: none_in_no_time;
           "none with nothing sent" >:: none_with_nothing_sent;
           "none while the camera turns" >:: none_while_the_camera_turns;
           "from where the player is by then"
           >:: from_where_the_player_is_by_then;
           "holds near where the player is by then"
           >:: holds_near_where_the_player_is_by_then;
         ])
