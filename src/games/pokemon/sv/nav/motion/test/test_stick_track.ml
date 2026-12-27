(* The count of the sticks between two places (Sv_motion.Stick_track), on made-up
   sticks: a run at 1 a second that follows the left stick 100 ms late. *)
open OUnit2
open Matchers
module Track = Sv_motion.Stick_track

type pose = Sv_motion.Goal_walk.pose = { x : float; y : float; heading : float }
[@@deriving test_matcher, show]

let near = float_equal ~epsilon:6e-3
let at x y heading = match_pose ~x:(near x) ~y:(near y) ~heading:(near heading)

let run ?(turn = 0.) hold_ms : Sv_rules.Walk_args.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (turn, 0.);
    hold_ms;
    jump = false;
    dash = false;
  }

let start = Track.start ~t_ms:1000. { x = 0.; y = 0.; heading = 0. }
let running = Track.sent start ~t_ms:1000. [ run 2000; run ~turn:0.5 1000 ]

let test_within_and_past_the_moves _ =
  assert_that (Track.at running 500.) (at 0. 0. 0.);
  assert_that (Track.at running 2000.) (at 0. 0.9 0.);
  assert_that (Track.at running 9000.)
    (Track.at running 5000. |> fun p -> at p.x p.y p.heading)

let test_new_sticks_take_over _ =
  let back = { (run 1000) with y = -1. } in
  let turned = Track.sent running ~t_ms:2000. [ back ] in
  (* The run ahead goes on for the 100 ms the player answers late. *)
  assert_that (Track.at turned 3000.) (at 0. 0.1 0.)

(* A picture of 1500 ms, read after the sticks of 2000 ms went out. *)
let test_new_sticks_keep_the_places_before _ =
  let stopped = Track.sent running ~t_ms:2000. [] in
  assert_that (Track.at stopped 1500.) (at 0. 0.4 0.)

let test_a_place_keeps_the_sticks _ =
  let placed =
    Track.placed running ~t_ms:1500. { x = 5.; y = 5.; heading = 90. }
  in
  assert_that (Track.at placed 2500.) (at 6. 5. 90.)

let () =
  run_test_tt_main
    ("stick_track"
    >::: [
           "within and past the moves" >:: test_within_and_past_the_moves;
           "new sticks take over" >:: test_new_sticks_take_over;
           "new sticks keep the places before"
           >:: test_new_sticks_keep_the_places_before;
           "a place keeps the sticks" >:: test_a_place_keeps_the_sticks;
         ])
