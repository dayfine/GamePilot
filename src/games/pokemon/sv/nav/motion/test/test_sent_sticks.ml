(* What was run of the sticks a walk sent (Sv_motion.Sent_sticks), and where they
   bring the player: 1 a second, 100 ms after the left stick. *)
open OUnit2
open Matchers
module Sent = Sv_motion.Sent_sticks

type pose = Sv_motion.Goal_walk.pose = { x : float; y : float; heading : float }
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

(* Moves are whole ms, times are not. *)
let to_the_nearest_ms _ =
  let sent = sent [ batch ~from_ms:0. [ hold 300; hold ~deg:90. 500 ] ] in
  run sent ~from_ms:100.6 ~to_ms:400.4 [ hold 199; hold ~deg:90. 101 ]

let a_batch_still_to_begin_is_dropped _ =
  let sent = Sent.let_go (sent [ first; batch ~from_ms:800. [ hold 900 ] ]) in
  run (sent ~at_ms:700.) ~from_ms:500. ~to_ms:1_000. [ hold 200; still 300 ]

(* From the first batch on: before it the player stood, but not in a battle. *)
let when_the_stick_was_let_go_until _ =
  let ahead from_ms = batch ~from_ms [ hold 4_000 ] in
  let first = sent [ ahead 300. ] in
  let stood = Sent.add (Sent.let_go first ~at_ms:700.) (ahead 2_000.) in
  let until sent = Sent.stood_until sent ~from_ms:0. ~to_ms:2_500. in
  assert_that (until stood) (near 2_000.);
  assert_that (until first) (near 2_500.);
  assert_that (until Sent.none) (near 2_500.);
  let battle_first = Sent.let_go Sent.none ~at_ms:300. in
  assert_that (until (Sent.add battle_first (ahead 2_000.))) (near 2_000.)

let the_left_stick_held_until_then _ =
  let right = batch ~from_ms:1_000. [ hold 200; hold ~deg:90. 300 ] in
  let left = Sent.left_until (sent [ first; right ]) in
  let is (x, y) = pair (near x) (near y) in
  assert_that (left (-1.)) (is (0., 0.));
  assert_that (left 900.) (is (0., 1.));
  assert_that (left 1_300.) (is (1., 0.));
  assert_that (left 1_600.) (is (0., 0.));
  assert_that (left 1_200.) (is (0., 1.));
  assert_that (left 1_201.) (is (1., 0.))

let the_left_stick_that_far_in _ =
  let at ms = Sent.stick_at ~ms [ hold 200; hold ~deg:90. 300 ] in
  let is (x, y) = pair (near x) (near y) in
  assert_that (at 0) (is (0., 1.));
  assert_that (at 199) (is (0., 1.));
  assert_that (at 200) (is (1., 0.));
  assert_that (at 499) (is (1., 0.));
  assert_that (at 500) (is (0., 0.))

let whether_they_run_out _ =
  let sent = sent [ batch ~from_ms:1_000. [ hold 500 ] ] in
  let stands ~from_ms = Sent.stands_within sent ~from_ms ~ms:400. in
  let is want = equal_to ~printer:string_of_bool want in
  assert_that (stands ~from_ms:1_050.) (is false);
  assert_that (stands ~from_ms:1_200.) (is true);
  assert_that (stands ~from_ms:800.) (is false);
  let looking =
    batch ~from_ms:0. [ { (still 500) with right_stick = (1., 0.) } ]
  in
  assert_that
    (Sent.stands_within (Sent.add Sent.none looking) ~from_ms:0. ~ms:400.)
    (is false)

(* A hold told of later is still in them. *)
let only_what_was_asked_for_by_then _ =
  let dodge = batch ~asked_ms:900. ~from_ms:1_000. [ hold ~deg:30. 900 ] in
  let sent = sent [ first; dodge ] in
  run (Sent.asked_by sent 800.) ~from_ms:900. ~to_ms:1_100. [ hold 200 ];
  run (Sent.asked_by sent 900.) ~from_ms:900. ~to_ms:1_100.
    [ hold 100; hold ~deg:30. 100 ];
  let held = Sent.held sent ~from_ms:1_000. ~to_ms:1_500. in
  let place =
    Sent.run_on (Sent.asked_by held 800.) Sv_motion.Motion.on_foot ~from_ms:0.
      { x = 0.; y = 0.; heading = 0. }
      ~to_ms:2_000.
  in
  assert_that place (at 0. 1.4 0.)

(* {1 Where they bring the player} *)

let origin = { x = 0.; y = 0.; heading = 0. }

let reaches ?(from_ms = 1_000.) ?(from = origin) sent to_ms =
  Sent.run_on sent Sv_motion.Motion.on_foot ~from_ms from ~to_ms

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

(* At a rock from 1 s to 2.5 s. The player answers 100 ms late: they run on for
   that long, and as long after it they still stand. *)
let held_they_only_turn _ =
  let turning = sent [ batch ~from_ms:0. [ hold ~camera:0.35 9_000 ] ] in
  let held = Sent.held turning ~from_ms:1_000. ~to_ms:2_500. in
  let place_at ms = reaches ~from_ms:0. held ms in
  let there = place_at 1_100. in
  let turned = (reaches ~from_ms:0. turning 2_600.).heading in
  assert_that
    (reaches ~from_ms:0. turning 1_100.)
    (at there.x there.y there.heading);
  assert_that (place_at 2_600.) (at there.x there.y turned);
  assert_that
    (Sent.between held ~from_ms:0. ~to_ms:2_500.)
    (equal_to (Sent.between turning ~from_ms:0. ~to_ms:2_500.))

let from_the_first_batch _ =
  let first = batch ~from_ms:400. [ hold 500 ] in
  assert_that (Sent.began (sent [])) is_none;
  assert_that
    (Sent.began (sent [ first; batch ~from_ms:900. [ hold 500 ] ]))
    (is_some_and (float_equal 400.))

let not_from_sticks_let_go _ =
  let t = Sent.let_go (sent []) ~at_ms:200. in
  assert_that (Sent.began t) is_none;
  assert_that
    (Sent.began (Sent.add t (batch ~from_ms:400. [ hold 500 ])))
    (is_some_and (float_equal 400.))

let ahead = sent [ batch ~from_ms:0. [ hold 9_000 ] ]

let on_from_a_hold _ =
  let held = Sent.held ahead ~from_ms:1_000. ~to_ms:2_500. in
  assert_that (reaches ~from_ms:2_500. held 3_000.) (at 0. 0.4 0.)

let each_hold_counts _ =
  let first held = Sent.held held ~from_ms:1_000. ~to_ms:2_000. in
  let second held = Sent.held held ~from_ms:4_000. ~to_ms:4_500. in
  let reached held = reaches ~from_ms:0. held 6_000. in
  assert_that (reached (second (first ahead))) (at 0. 4.4 0.);
  assert_that (reached (first (second ahead))) (at 0. 4.4 0.)

(* Picture by picture, and once too long. *)
let the_last_told_of_a_hold _ =
  let told held to_ms = Sent.held held ~from_ms:1_000. ~to_ms in
  let held = List.fold_left told ahead [ 1_500.; 3_000.; 2_000. ] in
  assert_that (reaches ~from_ms:0. held 5_000.) (at 0. 3.9 0.)

(* Pushed to the right all the way: 88 a second. *)
let turning = sent [ batch ~from_ms:0. [ hold ~camera:1. 9_000 ] ]
let heading_at ?from_ms sent ms = (reaches ?from_ms sent ms).heading
let seen = Sent.turned turning ~from_ms:1_000. ~to_ms:2_000. ~deg:40.

(* Along a wall: 40 were seen of the 88 asked for. Headings are from -180 to
   180. *)
let a_turn_seen_counts_for_its_time _ =
  let from_start = heading_at ~from_ms:0. seen in
  assert_that (from_start 1_000.) (near 88.);
  assert_that (from_start 2_000.) (near 128.);
  assert_that (from_start 3_000.) (near (-144.));
  assert_that (heading_at ~from_ms:1_500. seen 2_500.) (near 64.);
  assert_that (heading_at ~from_ms:2_000. seen 3_000.) (near 88.)

let each_turn_seen_counts _ =
  let seen = Sent.turned seen ~from_ms:3_000. ~to_ms:3_500. ~deg:0. in
  assert_that (heading_at ~from_ms:0. seen 4_000.) (near (-100.))

let a_turn_seen_counted_from_before_the_sticks _ =
  let from_before = heading_at ~from_ms:(-500.) seen in
  assert_that (from_before 1_000.) (near 88.);
  assert_that (from_before 2_000.) (near 128.);
  assert_that (from_before 3_000.) (near (-144.))

(* Turned by the game itself, both sticks let go or run out. *)
let a_turn_seen_without_a_push _ =
  let none = Sent.turned (sent [ first ]) in
  let seen = none ~from_ms:1_000. ~to_ms:2_000. ~deg:(-30.) in
  assert_that (heading_at ~from_ms:0. seen 3_000.) (near (-30.));
  let past = none ~from_ms:5_000. ~to_ms:6_000. ~deg:20. in
  assert_that (heading_at ~from_ms:0. past 7_000.) (near 20.)

let a_turn_seen_in_no_time _ =
  let seen = Sent.turned turning ~from_ms:1_000. ~to_ms:1_000. ~deg:40. in
  assert_that (heading_at ~from_ms:0. seen 2_000.) (near 176.)

let () =
  run_test_tt_main
    ("sent sticks"
    >::: [
           "from the first batch" >:: from_the_first_batch;
           "not from sticks let go" >:: not_from_sticks_let_go;
           "each until the next began" >:: each_until_the_next_began;
           "let go where they ran out" >:: let_go_where_they_ran_out;
           "nothing from a battle on" >:: nothing_from_a_battle_on;
           "to the nearest ms" >:: to_the_nearest_ms;
           "a batch still to begin is dropped"
           >:: a_batch_still_to_begin_is_dropped;
           "let go until" >:: when_the_stick_was_let_go_until;
           "the left stick held until then" >:: the_left_stick_held_until_then;
           "the left stick that far in" >:: the_left_stick_that_far_in;
           "whether they run out" >:: whether_they_run_out;
           "only what was asked for by then" >:: only_what_was_asked_for_by_then;
           "within and past the moves" >:: within_and_past_the_moves;
           "new sticks take over" >:: new_sticks_take_over;
           "new sticks keep the places before"
           >:: new_sticks_keep_the_places_before;
           "on from a place" >:: on_from_a_place;
           "held, they only turn" >:: held_they_only_turn;
           "on from a hold" >:: on_from_a_hold;
           "each hold counts" >:: each_hold_counts;
           "the last told of a hold" >:: the_last_told_of_a_hold;
           "a turn seen counts for its time" >:: a_turn_seen_counts_for_its_time;
           "each turn seen counts" >:: each_turn_seen_counts;
           "a turn seen counted from before the sticks"
           >:: a_turn_seen_counted_from_before_the_sticks;
           "a turn seen without a push" >:: a_turn_seen_without_a_push;
           "a turn seen in no time" >:: a_turn_seen_in_no_time;
         ])
