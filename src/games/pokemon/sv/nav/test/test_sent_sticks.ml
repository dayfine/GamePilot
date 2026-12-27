(* What was run of the sticks a walk sent (Sv_nav.Sent_sticks), and where they
   bring the player: 1 a second, 100 ms after the left stick. *)
open OUnit2
open Matchers
module Sent = Sv_nav.Sent_sticks

type pose = Sv_nav.Goal_walk.pose = { x : float; y : float; heading : float }
[@@deriving test_matcher, show]

let near = float_equal ~epsilon:6e-3
let at x y heading = match_pose ~x:(near x) ~y:(near y) ~heading:(near heading)

let hold ?(deg = 0.) ?(camera = 0.) hold_ms : Sv_rules.Walk_args.stick_move =
  let angle = deg *. Float.pi /. 180. in
  {
    x = sin angle;
    y = cos angle;
    right_stick = (camera, 0.);
    hold_ms;
    jump = false;
    dash = false;
  }

let still hold_ms = { (hold hold_ms) with x = 0.; y = 0. }

let batch ?asked_ms ~from_ms moves : Sent.batch =
  let asked_ms = Option.value asked_ms ~default:from_ms in
  { asked_ms; from_ms; moves }

let sent = List.fold_left Sent.add Sent.none
let first = batch ~from_ms:0. [ hold 4_000 ]

(* {1 What was run} *)

let run sent ~from_ms ~to_ms wanted =
  assert_that
    (Sent.between sent ~from_ms ~to_ms)
    (elements_are (List.map equal_to wanted))

let each_until_the_next_began _ =
  let right = batch ~from_ms:1_000. [ hold ~deg:90. 500; hold 2_000 ] in
  let sent = sent [ first; right ] in
  run sent ~from_ms:600. ~to_ms:1_700. [ hold 400; hold ~deg:90. 500; hold 200 ];
  run sent ~from_ms:1_200. ~to_ms:1_300. [ hold ~deg:90. 100 ];
  run sent ~from_ms:1_600. ~to_ms:1_700. [ hold 100 ];
  run sent ~from_ms:200. ~to_ms:300. [ hold 100 ]

let let_go_where_they_ran_out _ =
  let sent =
    sent [ batch ~from_ms:0. [ hold 300 ]; batch ~from_ms:500. [ hold 300 ] ]
  in
  run sent ~from_ms:0. ~to_ms:900. [ hold 300; still 200; hold 300; still 100 ]

let nothing_from_a_battle_on _ =
  let sent = Sent.let_go (sent [ first ]) ~at_ms:700. in
  run sent ~from_ms:500. ~to_ms:1_000. [ hold 200; still 300 ]

let when_the_stick_was_let_go_until _ =
  let after = batch ~from_ms:2_000. [ hold 4_000 ] in
  let stood = Sent.add (Sent.let_go (sent [ first ]) ~at_ms:700.) after in
  let until sent = Sent.stood_until sent ~from_ms:0. ~to_ms:2_500. in
  assert_that (until stood) (near 2_000.);
  let again = Sent.let_go stood ~at_ms:2_200. in
  let on = Sent.add again (batch ~from_ms:2_300. [ hold 4_000 ]) in
  assert_that (until on) (near 2_300.);
  assert_that (until (sent [ first ])) (near 2_500.)

let only_what_was_asked_for_by_then _ =
  let dodge = batch ~asked_ms:900. ~from_ms:1_000. [ hold ~deg:30. 900 ] in
  let sent = sent [ first; dodge ] in
  run (Sent.asked_by sent 800.) ~from_ms:900. ~to_ms:1_100. [ hold 200 ]

let when_the_first_began _ =
  let began = field Sent.began in
  assert_that Sent.none (began is_none);
  assert_that
    (sent [ batch ~asked_ms:200. ~from_ms:500. [ hold 300 ]; first ])
    (began (is_some_and (near 500.)))

let right = hold ~deg:90. 500
let left_of x y = pair (near x) (near y)

let the_left_stick_at_a_time _ =
  let moves = [ hold 300; right ] in
  let sent = sent [ batch ~from_ms:1_000. moves ] in
  let each_at (ms, x, y) =
    assert_that (Sent.stick_at ~ms moves) (left_of x y);
    assert_that (Sent.left_at sent (float_of_int (1_000 + ms))) (left_of x y)
  in
  List.iter each_at
    [ (0, 0., 1.); (299, 0., 1.); (300, 1., 0.); (799, 1., 0.); (800, 0., 0.) ];
  assert_that (Sent.left_at sent 999.) (left_of 0. 0.)

(* A stand in which the camera still turns is none. *)
let whether_both_are_let_go _ =
  let turning = { (still 400) with right_stick = (0.5, 0.) } in
  let sent = sent [ batch ~from_ms:0. [ hold 600; turning ] ] in
  let stands ms = Sent.stands_within sent ~from_ms:0. ~ms in
  assert_that (stands 1_000.) (equal_to false);
  assert_that (stands 1_001.) (equal_to true)

(* {1 Where they bring the player} *)

let origin = { x = 0.; y = 0.; heading = 0. }

let reaches ?(from_ms = 1_000.) ?(from = origin) sent to_ms =
  Sent.run_on sent Sv_nav.Motion.on_foot ~from_ms from ~to_ms

let running =
  sent [ batch ~from_ms:1_000. [ hold 2_000; hold ~camera:0.5 1_000 ] ]

let within_and_past_the_moves _ =
  assert_that (reaches running 500.) (at 0. 0. 0.);
  assert_that (reaches running 2_000.) (at 0. 0.9 0.);
  let ended = reaches running 5_000. in
  assert_that (reaches running 9_000.) (at ended.x ended.y ended.heading)

(* The run ahead goes on for the 100 ms the player answers late. *)
let new_sticks_take_over _ =
  let back =
    Sent.add running (batch ~from_ms:2_000. [ hold ~deg:180. 1_000 ])
  in
  assert_that (reaches back 3_000.) (at 0. 0.1 0.)

(* A picture of 1500 ms, read after the sticks of 2000 ms went out. *)
let new_sticks_keep_the_places_before _ =
  let stopped = Sent.let_go running ~at_ms:2_000. in
  assert_that (reaches stopped 1_500.) (at 0. 0.4 0.)

let on_from_a_place _ =
  let from = { x = 5.; y = 5.; heading = 90. } in
  assert_that (reaches ~from_ms:1_500. ~from running 2_500.) (at 6. 5. 90.)

(* Pressed against a rock from 1 s to 2.5 s, told picture by picture. *)
let held_they_only_turn _ =
  let turning = sent [ batch ~from_ms:0. [ hold ~camera:0.35 9_000 ] ] in
  let to_ms = 2_500. in
  let held = Sent.held (Sent.held turning ~from_ms:1_000. ~to_ms:2_000.) in
  let held = held ~from_ms:1_000. ~to_ms in
  let at_rock = reaches ~from_ms:0. held 1_100. in
  let turned = (reaches ~from_ms:0. turning to_ms).heading in
  assert_that (reaches ~from_ms:0. held to_ms) (at at_rock.x at_rock.y turned);
  assert_that
    (Sent.between held ~from_ms:0. ~to_ms)
    (equal_to (Sent.between turning ~from_ms:0. ~to_ms))

(* Free again, they stand for the 100 ms the player answers late. *)
let on_from_a_hold _ =
  let sent = sent [ batch ~from_ms:0. [ hold 9_000 ] ] in
  let held = Sent.held sent ~from_ms:1_000. ~to_ms:2_500. in
  assert_that (reaches ~from_ms:2_500. held 3_000.) (at 0. 0.4 0.)

let () =
  run_test_tt_main
    ("sent sticks"
    >::: [
           "each until the next began" >:: each_until_the_next_began;
           "let go where they ran out" >:: let_go_where_they_ran_out;
           "nothing from a battle on" >:: nothing_from_a_battle_on;
           "let go until" >:: when_the_stick_was_let_go_until;
           "only what was asked for by then" >:: only_what_was_asked_for_by_then;
           "when the first began" >:: when_the_first_began;
           "the left stick at a time" >:: the_left_stick_at_a_time;
           "whether both are let go" >:: whether_both_are_let_go;
           "within and past the moves" >:: within_and_past_the_moves;
           "new sticks take over" >:: new_sticks_take_over;
           "new sticks keep the places before"
           >:: new_sticks_keep_the_places_before;
           "on from a place" >:: on_from_a_place;
           "held, they only turn" >:: held_they_only_turn;
           "on from a hold" >:: on_from_a_hold;
         ])
