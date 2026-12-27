(* Where a walk has the player and its camera (Sv_place.Walk_estimate), on made-up
   sticks: what each correction changes, for all that is asked later. *)
open OUnit2
open Matchers
module Estimate = Sv_place.Walk_estimate
module Motion = Sv_motion.Motion
module Walk = Sv_rules.Walk_args

type pose = Sv_motion.Goal_walk.pose = { x : float; y : float; heading : float }
[@@deriving test_matcher, show]

let near = float_equal ~epsilon:0.01
let at x y heading = match_pose ~x:(near x) ~y:(near y) ~heading:(near heading)
let degrees = float_equal ~epsilon:0.5
let less = lt (module Float_ord)
let more = gt (module Float_ord)

let move ?(up = 0.) hold_ms : Walk.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (0., up);
    hold_ms;
    jump = false;
    dash = false;
  }

let start ?(tilt = Estimate.usual_tilt) () =
  Estimate.start Sv_motion.Loop_delays.on_console Motion.on_foot ~tilt
    { x = 0.; y = 0.; heading = 0. }

let sent ?(from_ms = 0.) moves t =
  Estimate.sent t { asked_ms = from_ms; from_ms; moves }

let ahead_at t t_ms = (Estimate.at t ~t_ms).y

(* {1 The place} *)

let running () = start () |> sent ~from_ms:1_000. [ move 60_000 ]

let from_its_first_sticks_on _ =
  assert_that (Estimate.at (start ()) ~t_ms:9_000.) (at 0. 0. 0.);
  assert_that (Estimate.at (running ()) ~t_ms:900.) (at 0. 0. 0.);
  assert_that (Estimate.at (running ()) ~t_ms:3_000.) (at 0. 1.9 0.)

let a_believed_place_moves_it _ =
  let t, believed =
    Estimate.look (running ())
      {
        taken_ms = 3_000.;
        read_ms = 3_300.;
        place = { x = 0.2; y = 2.1; heading = 0. };
      }
  in
  assert_that believed (is_some_and __);
  assert_that (Estimate.at t ~t_ms:5_000.) (at 0.2 4.1 0.)

let a_doubted_place_does_not _ =
  let t, believed =
    Estimate.look (running ())
      {
        taken_ms = 3_000.;
        read_ms = 3_300.;
        place = { x = 5.; y = 2.; heading = 0. };
      }
  in
  assert_that believed is_none;
  assert_that (Estimate.at t ~t_ms:5_000.) (at 0. 3.9 0.)

(* Turning fast, a picture of 3 s shows the player as of 2.7 s: later ones are
   taken to be as late. *)
let due_as_late_as_the_last_picture _ =
  let turning = { (move 60_000) with right_stick = (1., 0.) } in
  let t = start () |> sent ~from_ms:1_000. [ turning ] in
  let place = Estimate.at t ~t_ms:2_700. in
  let t, believed =
    Estimate.look t { taken_ms = 3_000.; read_ms = 3_100.; place }
  in
  assert_that believed (is_some_and __);
  let due = Estimate.due t ~t_ms:4_000.
  and then_ = Estimate.at t ~t_ms:3_700. in
  assert_that due (at then_.x then_.y then_.heading);
  assert_that due.heading (not_ (near (Estimate.at t ~t_ms:4_000.).heading))

let one_taken_moves_it_however_far_off _ =
  let t =
    Estimate.take (running ())
      {
        taken_ms = 3_000.;
        read_ms = 3_300.;
        place = { x = 5.; y = 2.; heading = 0. };
      }
  in
  assert_that (Estimate.at t ~t_ms:5_000.) (at 5. 4. 0.)

let set_down_elsewhere _ =
  let there = { x = 3.; y = 1.; heading = 90. } in
  let t = Estimate.let_go (running ()) ~at_ms:4_000. in
  let t = Estimate.set_down t ~error:1. ~t_ms:9_000. there in
  assert_that (Estimate.at t ~t_ms:9_500.) (at 3. 1. 90.);
  let t = sent ~from_ms:10_000. [ move 4_000 ] t in
  assert_that (Estimate.at t ~t_ms:12_000.) (at 4.9 1. 90.)

(* Two places that agree, 5 beside the count: believed when it may be that far
   off. *)
let believes_5_beside t ~from_ms =
  let read t after_ms =
    let taken_ms = from_ms +. after_ms in
    let { x; y; heading } = Estimate.at t ~t_ms:taken_ms in
    Estimate.look t
      { taken_ms; read_ms = taken_ms; place = { x = x +. 5.; y; heading } }
  in
  let t, _ = read t 1_000. in
  Option.is_some (snd (read t 2_000.))

let no_less_sure_for_having_stood _ =
  let t = start () |> sent ~from_ms:60_000. [ move 60_000 ] in
  assert_that (believes_5_beside t ~from_ms:60_000.) (equal_to false)

(* Set down, the sticks let go, before any were sent. *)
let as_unsure_when_the_sticks_begin _ =
  let guessed error =
    let t = Estimate.let_go (start ()) ~at_ms:400. in
    Estimate.set_down t ~error ~t_ms:500. { x = 3.; y = 1.; heading = 0. }
    |> sent ~from_ms:60_000. [ move 60_000 ]
  in
  assert_that (believes_5_beside (guessed 4.) ~from_ms:60_000.) (equal_to true);
  assert_that (believes_5_beside (guessed 1.) ~from_ms:60_000.) (equal_to false);
  assert_that (Estimate.tilt_known_ms (guessed 1.)) (float_equal 60_000.)

let as_unsure_as_the_guess _ =
  let guessed error =
    Estimate.set_down (running ()) ~error ~t_ms:9_000.
      { x = 3.; y = 1.; heading = 0. }
  in
  assert_that (believes_5_beside (guessed 4.) ~from_ms:9_000.) (equal_to true);
  assert_that (believes_5_beside (guessed 1.) ~from_ms:9_000.) (equal_to false)

(* At a rock from 4 s to 6 s, and past it. *)
let held_it_is_not_counted_on _ =
  let t = Estimate.held (running ()) ~from_ms:4_000. ~to_ms:6_000. in
  assert_that (ahead_at t 6_000. -. ahead_at t 4_000.) (near 0.1);
  assert_that (ahead_at t 7_000. -. ahead_at t 6_000.) (near 0.9)

(* {1 Where a stretch worked out ahead begins} *)

let turned_right : Walk.stick_move = { (move 60_000) with x = 1.; y = 0. }

let reckoned t ~start_ms ~now_ms =
  Estimate.reckoned t ~asked_ms:3_000. ~start_ms ~now_ms

(* Worked out by the sticks asked for until 3 s, for 4 s: straight on. A dodge
   has run to the right since 3.1 s, and it is not where the stretch begins. *)
let begins_where_the_old_sticks_led _ =
  let t = running () |> sent ~from_ms:3_100. [ turned_right ] in
  assert_that (Estimate.at t ~t_ms:4_000.) (at 0.8 2.1 0.);
  assert_that (reckoned t ~start_ms:4_000. ~now_ms:4_000.) (at 0. 2.9 0.)

(* A dodge that turned the camera too: the old sticks still lead straight on. *)
let begins_unturned_by_a_dodge _ =
  let turning = { (move 60_000) with right_stick = (0.35, 0.) } in
  let t = running () |> sent ~from_ms:3_100. [ turning ] in
  assert_that (Estimate.at t ~t_ms:4_000.).heading (gt (module Float_ord) 5.);
  assert_that (reckoned t ~start_ms:4_000. ~now_ms:4_000.) (at 0. 2.9 0.)

(* A place read since moves it as it moves the player. *)
let begins_beside_a_corrected_player _ =
  let place = { x = 0.2; y = 1.9; heading = 5. } in
  let t, believed =
    Estimate.look (running ()) { taken_ms = 3_000.; read_ms = 3_100.; place }
  in
  assert_that believed (is_some_and __);
  let ran = Estimate.at t ~t_ms:4_000. in
  assert_that
    (reckoned t ~start_ms:4_000. ~now_ms:3_500.)
    (at ran.x ran.y ran.heading)

(* {1 The camera} *)

let looks t t_ms = Estimate.tilt t ~t_ms

let stays_with_no_push _ =
  assert_that (looks (running ()) 8_000.) (degrees Estimate.usual_tilt)

let up_and_down _ =
  let pushed up = start () |> sent [ move 500; move ~up 200; move 5_000 ] in
  assert_that (looks (pushed 1.) 500.) (degrees Estimate.usual_tilt);
  assert_that (looks (pushed 1.) 2_000.) (less (Estimate.usual_tilt -. 5.));
  assert_that (looks (pushed (-1.)) 2_000.) (more (Estimate.usual_tilt +. 5.))

(* The opening of a plan that lowers the camera. *)
let lowered_from_anywhere _ =
  let opening = [ move ~up:(-1.) 1_500; move ~up:1. 180; move 5_000 ] in
  let after tilt = looks (start ~tilt () |> sent opening) 3_000. in
  assert_that (after 15.) (float_equal ~epsilon:2. Estimate.lowered_tilt);
  assert_that (after 40.) (float_equal ~epsilon:2. Estimate.lowered_tilt)

(* A push is counted once, however many pictures come. *)
let picture_by_picture _ =
  let t = start () |> sent [ move ~up:0.35 400; move 60_000 ] in
  let on t i =
    let from_ms = 100. *. float_of_int (i + 5) in
    Estimate.on_screen t ~t_ms:from_ms |> sent ~from_ms [ move 1_000 ]
  in
  let after = List.fold_left on t (List.init 95 Fun.id) in
  assert_that (looks after 10_000.) (float_equal ~epsilon:0.05 (looks t 450.));
  assert_that (looks after 10_000.) (less (Estimate.usual_tilt -. 1.))

let level_after_a_battle _ =
  let t = start () |> sent [ move ~up:(-1.) 1_000 ] in
  let t = Estimate.battle_over t ~t_ms:2_000. in
  assert_that (looks t 3_000.) (degrees 15.);
  assert_that (Estimate.tilt_known_ms t) (float_equal 2_000.)

(* Read in a picture of 2 s, told once later ones are on screen: a push of
   2.5 s comes on top. *)
let a_tilt_read_corrects_it _ =
  let t = start () |> sent [ move 2_500; move ~up:1. 100; move 9_000 ] in
  let t = Estimate.on_screen t ~t_ms:3_000. in
  let counted = looks t 3_000. in
  let read = Estimate.tilt_read t ~taken_ms:2_000. 34. in
  assert_that (looks read 2_400.) (float_equal 34.);
  assert_that (looks read 3_000.) (less 34.);
  assert_that (looks read 3_000.) (more counted);
  assert_that (Estimate.tilt_known_ms read) (float_equal 2_000.)

(* The push of 2.5 s is not yet in a picture of 2.65 s, and in one of 3 s. *)
let a_picture_is_late _ =
  let t = start () |> sent [ move 2_500; move ~up:1. 100; move 9_000 ] in
  let read taken_ms = Estimate.tilt_read t ~taken_ms 34. in
  assert_that (looks (read 2_650.) 4_000.) (less 30.);
  assert_that (looks (read 3_000.) 4_000.) (float_equal 34.)

let an_older_picture_changes_nothing _ =
  let t = start () |> sent [ move 2_500; move ~up:1. 100; move 9_000 ] in
  let t = Estimate.tilt_read t ~taken_ms:3_000. 34. in
  let t = Estimate.on_screen t ~t_ms:2_000. in
  assert_that (looks t 4_000.) (float_equal 34.);
  let t = Estimate.tilt_read t ~taken_ms:2_000. 20. in
  assert_that (looks t 4_000.) (float_equal 34.);
  assert_that (Estimate.tilt_known_ms t) (float_equal 3_000.)

(* The push that begins at 2.5 s, from where the camera looks before it and from elsewhere. *)
let what_the_sticks_tilt _ =
  let t = start () |> sent [ move 2_500; move ~up:1. 100; move 9_000 ] in
  let tilted tilt = Estimate.tilted t ~tilt ~from_ms:2_400. ~to_ms:3_000. in
  let first = looks t 2_400. in
  assert_that (tilted first) (float_equal (looks t 3_000. -. first));
  assert_that (tilted first) (less (-1.));
  let read = Estimate.tilt_read t ~taken_ms:2_400. 34. in
  assert_that (tilted 34.) (float_equal (looks read 3_000. -. 34.));
  assert_that
    (Estimate.tilted t ~tilt:34. ~from_ms:3_000. ~to_ms:9_000.)
    (float_equal 0.)

let a_picture_shows_the_stick_before_it _ =
  let lag = Sv_motion.Loop_delays.on_console.picture_lag_ms in
  assert_that
    (Estimate.shown_ms (start ()) 3_000.)
    (float_equal (3_000. -. lag))

let known_from_the_first_sticks _ =
  assert_that (Estimate.tilt_known_ms (start ())) (float_equal 0.);
  assert_that (Estimate.tilt_known_ms (running ())) (float_equal 1_000.)

let a_tilt_from_before_the_flee_is_not_believed _ =
  let t = Estimate.battle_over (running ()) ~t_ms:5_000. in
  let t = Estimate.tilt_read t ~taken_ms:4_900. 34. in
  assert_that (looks t 6_000.) (degrees 15.);
  assert_that (Estimate.tilt_known_ms t) (float_equal 5_000.)

let () =
  run_test_tt_main
    ("walk estimate"
    >::: [
           "from its first sticks on" >:: from_its_first_sticks_on;
           "a believed place moves it" >:: a_believed_place_moves_it;
           "a doubted place does not" >:: a_doubted_place_does_not;
           "due as late as the last picture" >:: due_as_late_as_the_last_picture;
           "one taken moves it" >:: one_taken_moves_it_however_far_off;
           "set down elsewhere" >:: set_down_elsewhere;
           "no less sure for having stood" >:: no_less_sure_for_having_stood;
           "as unsure as the guess" >:: as_unsure_as_the_guess;
           "as unsure when the sticks begin" >:: as_unsure_when_the_sticks_begin;
           "held, it is not counted on" >:: held_it_is_not_counted_on;
           "begins where the old sticks led" >:: begins_where_the_old_sticks_led;
           "begins unturned by a dodge" >:: begins_unturned_by_a_dodge;
           "begins beside a corrected player"
           >:: begins_beside_a_corrected_player;
           "stays with no push" >:: stays_with_no_push;
           "up and down" >:: up_and_down;
           "lowered from anywhere" >:: lowered_from_anywhere;
           "picture by picture" >:: picture_by_picture;
           "level after a battle" >:: level_after_a_battle;
           "a tilt read corrects it" >:: a_tilt_read_corrects_it;
           "a picture is late" >:: a_picture_is_late;
           "an older picture changes nothing"
           >:: an_older_picture_changes_nothing;
           "what the sticks tilt" >:: what_the_sticks_tilt;
           "a picture shows the stick before it"
           >:: a_picture_shows_the_stick_before_it;
           "known from the first sticks" >:: known_from_the_first_sticks;
           "a tilt from before the flee"
           >:: a_tilt_from_before_the_flee_is_not_believed;
         ])
