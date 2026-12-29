(* Sv_dodging.Next_sticks: what a walk goes on with after a batch. *)
open OUnit2
open Matchers
open Made_up_walk
open Known_after_a_run
open Made_up_state
module Next = Sv_dodging.Next_sticks
module Stretch = Sv_dodging.Stretch_progress
module Stands = Sv_dodging.Walk_stands
module Moves = Sv_motion.Stick_moves
module Pose = Sv_motion.Walk_pose

let near v = float_equal ~epsilon:0.02 v
let is want = equal_to ~printer:string_of_bool want
let count want = equal_to ~printer:string_of_int want
let t_ms = 2_400.
let turn (walk : Walk.state) = walk.turn

(* Its last frame asked for this turn, not sent yet. *)
let asking deg (walk : Walk.state) =
  { walk with turn = Batch_turn.wants walk.turn deg }

let has_turn ~deg ~want ~since ~asked walk =
  assert_that (turn walk).deg (near deg);
  assert_that (turn walk).want (near want);
  assert_that (turn walk).since_ms (near since);
  assert_that (turn walk).asked_ms asked

(* {1 The time between two batches} *)

let sticks_start_a_swap_after_their_frame _ =
  assert_that (Next.swap_ms standing) (count 160);
  assert_that (Next.starts_ms standing ~at_ms:t_ms) (near 2_560.)

(* {1 The rest of the same moves} *)

(* Sent with 20 degrees at 0.5 s; its last frame asked for 30. *)
let turning =
  let walk = walking ~want:20. seen_nothing in
  let sent = Batch_turn.turned walk.turn ~at_ms:500. in
  { walk with turn = Batch_turn.wants sent 30. }

let asked_at want = is_some_and (near want)

let by_the_turn_asked_for _ =
  Next.turned turning ~at_ms:t_ms
  |> has_turn ~deg:30. ~want:30. ~since:t_ms ~asked:(asked_at t_ms)

let by_the_turn_it_had _ =
  Next.on_as_it_ran turning ~at_ms:t_ms
  |> has_turn ~deg:20. ~want:20. ~since:500. ~asked:(asked_at t_ms)

let the_old_ones_run_on _ =
  Next.held_on (held 25. turning) ~at_ms:t_ms
  |> has_turn ~deg:25. ~want:25. ~since:t_ms ~asked:(asked_at t_ms)

let asked = Next.turned turning ~at_ms:t_ms

let what_is_left_after_the_swap _ =
  let left walk ms = Next.left_after_swap standing walk ms in
  assert_that
    (List.map (left asked) [ 1_000; 320; 300; 160; 100; 0 ])
    (elements_are (List.map count [ 840; 160; 160; 160; 100; 0 ]));
  assert_that (left (held 0. asked) 1_000) (count 1_000)

let bend = ahead ~camera:(0.5, 0.) 1_000
let to_the_right = { (ahead 2_000) with x = 1.; y = 0. }
let bent = [ ahead 2_000; bend; to_the_right ]

(* The bend takes the camera from 150 degrees past 180, after the new sticks'
   start. *)
let facing_back =
  Estimate.start Sv_motion.Loop_delays.on_console Sv_motion.Motion.on_foot
    ~tilt:Estimate.lowered_tilt
    { x = 0.; y = 0.; heading = 150. }
  |> sent ~from_ms:0. bent

let turns moves =
  Sv_ways.Camera_bends.turned (Estimate.motion facing_back) moves

let ends_facing = Sv_motion.Recorded_path.wrap (150. +. turns bent)

let on_the_bend (walk : Walk.state) =
  { walk with stretch = Stretch.along walk.stretch ~ends_facing }

let left_of_the_bend walk ~hold_ms =
  Next.moves_left facing_back (on_the_bend walk) bent ~hold_ms

(* The new sticks start 0.56 s into the bend. With 2.44 s to go the rest of it is
   0.44 s; with 2.8 s to go 0.36 s of it is over. *)
let the_bend_is_not_made_twice _ =
  let at_start = Estimate.at facing_back ~t_ms:2_560. in
  assert_that
    (turns (left_of_the_bend asked ~hold_ms:2_440))
    (near (turns [ { bend with hold_ms = 440 } ]));
  let left = left_of_the_bend asked ~hold_ms:2_800 in
  assert_that (Moves.total_ms left) (count 2_800);
  assert_that
    (Moves.last ~hold_ms:2_000 left)
    (elements_are [ equal_to to_the_right ]);
  assert_that
    (Sv_motion.Recorded_path.wrap
       (at_start.heading +. turns left -. ends_facing))
    (float_equal ~epsilon:0.5 0.)

let the_whole_bend_where_nothing_ran_on _ =
  assert_that
    (turns (left_of_the_bend (held 0. asked) ~hold_ms:2_800))
    (near (turns [ { bend with hold_ms = 800 } ]))

(* {1 A batch starts} *)

let known_when_they_start _ =
  let walk = asking 45. (held 30. (walking seen_nothing)) in
  let walk =
    Next.started running walk ~start:2_500. [ to_the_right; ahead 1_000 ]
  in
  let line = walk.known.walk and there = Estimate.at running ~t_ms:2_500. in
  assert_that walk.known.at_ms (near 2_500.);
  assert_that (Line.held line) (near 30.);
  assert_that (Pose.heading (Line.pose line)) (near 90.);
  assert_that (Pose.at (Line.pose line)) (pair (near there.y) (near there.x))

(* Turned by 90 degrees they run to the right. *)
let sent_as_turned _ =
  let out walk = Next.sent standing walk ~start:2_560. [ ahead 3_000 ] in
  let estimate = out (asking 45. (held 90. (walking seen_nothing))) in
  let there = Estimate.at estimate ~t_ms:4_560. in
  assert_that there.x (gt (module Float_ord) 1.8);
  assert_that there.y (near 0.)

let known_from_the_frame_that_asked _ =
  let by asked_ms walk =
    let estimate = Next.sent standing walk ~start:2_560. [ ahead 3_000 ] in
    (Estimate.reckoned estimate ~asked_ms ~start_ms:4_560. ~now_ms:4_560.).y
  in
  let ran = gt (module Float_ord) 1.5 in
  assert_that (by 2_390. asked) (near 0.);
  assert_that (by 2_410. asked) ran;
  assert_that (by 2_550. (held 0. asked)) (near 0.);
  assert_that (by 2_570. (held 0. asked)) ran

(* {1 A new stretch} *)

let new_parts, _ = Stands.runs_then_stands [ ahead 4_000 ]

(* A line to the left, 53 degrees off the old one's; the first stick pushed is 30
   to the right. *)
let laid : Sv_ways.Path_sticks.laid =
  {
    moves = [ Moves.still 100; { (ahead 3_900) with x = 0.5; y = sqrt 0.75 } ];
    line = Sv_motion.Recorded_path.of_points [ (2., 0.); (5., -4.) ];
    ends_facing = 12.;
  }

let onto ?(batch = batch) ?(turn_due = false) ?(at_ms = t_ms) walk =
  Next.onto_way batch walk ~at_ms ~turn_due new_parts laid

let dodging = held 40. dodging

let escaping =
  let alert : Sv_avoid.Things_seen.alert = { bearing_deg = 0.; under = None } in
  held 40. (walking (after_seeing { nothing_seen with alert = Some alert }))

let from_the_rock =
  { (held 40. (walking seen_nothing)) with wall = from_a_rock }

let these_are_what_they_say _ =
  let plan (walk : Walk.state) = walk.known.plan in
  assert_that (Planned.dodging (plan dodging)) (is true);
  assert_that (Planned.dodging (plan escaping)) (is false);
  assert_that (Planned.escaping (plan escaping) ~t_ms) (is true);
  assert_that (Wall.turning from_the_rock.wall) (is true)

(* 40 degrees off the old stick is 10 off the new one. *)
let a_turn_under_way_keeps_its_way _ =
  List.iter
    (fun walk ->
      let after = onto walk in
      has_turn after ~deg:10. ~want:10. ~since:neg_infinity
        ~asked:(asked_at t_ms);
      assert_that (turn after).off_its_way (is true))
    [ dodging; escaping; from_the_rock ]

(* A new line is laid as if its old sticks had not been turned by this. *)
let the_turn_it_keeps _ =
  let kept ?(batch = batch) ?(at_ms = t_ms) = Next.kept_turn batch ~at_ms in
  assert_that
    (List.map kept [ dodging; escaping; from_the_rock ])
    (each (near 40.));
  assert_that (kept (asking 45. dodging)) (near 40.);
  assert_that (kept (held 40. (walking seen_nothing))) (near 0.);
  assert_that (kept ~at_ms:4_000. escaping) (near 0.);
  let rests = { batch with sent = [ ahead 2_300; Moves.still 500 ] } in
  assert_that (kept ~batch:rests dodging) (near 0.)

(* The second line is the first again. *)
let as_well_onto_a_second_line _ =
  assert_that (turn (onto (onto dodging))).deg (near 10.)

(* 160 degrees left of the old stick is 190 left of the new one. *)
let turned_the_shorter_way_round _ =
  assert_that (turn (onto (held (-160.) from_the_rock))).deg (near 170.)

let the_turn_the_frame_asks_for _ =
  let asking = asking 45. dodging in
  onto ~turn_due:true asking
  |> has_turn ~deg:15. ~want:15. ~since:t_ms ~asked:(asked_at t_ms);
  onto asking
  |> has_turn ~deg:10. ~want:10. ~since:neg_infinity ~asked:(asked_at t_ms)

let straight_along_it_otherwise _ =
  let after = onto (held 40. (walking seen_nothing)) in
  has_turn after ~deg:0. ~want:0. ~since:neg_infinity ~asked:(asked_at t_ms);
  assert_that (turn after).off_its_way (is false)

(* The escape is over 1.5 s after the mark was seen last. *)
let once_the_escape_is_over _ =
  let after = onto ~at_ms:4_000. escaping in
  assert_that (turn after).deg (near 0.)

(* The stick rested when the frame came: at 2.4 s, and before that it ran. *)
let nothing_is_turned_from_a_stand _ =
  let rests = { batch with sent = [ ahead 2_300; Moves.still 500 ] } in
  assert_that (turn (onto ~batch:rests dodging)).deg (near 0.);
  let later = { rests with began_ms = 200. } in
  assert_that (turn (onto ~batch:later dodging)).deg (near 10.);
  let touched = { (ahead 5_000) with y = 0.1 } in
  let barely = { batch with sent = [ touched ] } in
  assert_that (turn (onto ~batch:barely dodging)).deg (near 0.)

(* Off its line, with nothing left to dodge. *)
let still_beside_its_line _ =
  let look (known : Known.t) =
    let ground : Planned.ground =
      { room = Sv_avoid.Free_way.not_measured; rocks = []; known = [] }
    in
    Planned.seen known.plan ~ground ~walk:known.walk ~t_ms ~stick:(0., 1.)
      ~held:0. nothing_seen
    |> Known.with_plan known
  in
  let after = onto (walking (look (off 0.5 seen_nothing))) in
  assert_that (turn after).deg (near 0.);
  assert_that (turn after).off_its_way (is true)

let the_line_is_new_and_the_plane_is_not _ =
  let after = onto dodging in
  let pose (walk : Walk.state) = Line.pose walk.known.walk in
  let y, x = Pose.at (pose dodging) in
  assert_that (Pose.at (pose after)) (pair (near y) (near x));
  assert_that (Pose.heading (pose after)) (near 30.);
  assert_that
    (Sv_motion.Recorded_path.end_point (Pose.path (pose after)))
    (pair (near 5.) (near (-4.)));
  assert_that (Planned.dodging after.known.plan) (is true);
  assert_that after.known.at_ms (near dodging.known.at_ms);
  assert_that after.stretch.parts.runs_ms (count 4_000);
  assert_that after.stretch.ends_facing (near 12.)

let the_stretch_starts_over _ =
  let into = Stretch.into_tail dodging.stretch ~ms:1_000 in
  let stretch = Stretch.batch_begins into ~hold_ms:1_000 in
  let after = onto { dodging with stretch } in
  assert_that after.stretch.played_ms (count 0);
  assert_that after.stretch.tail (is false);
  assert_that after.stretch.tail_left (count Stretch.max_tail_ms)

(* {1 The end of its line} *)

(* Taken off its way, the player there against a line 3 long. *)
let at ?(turned = true) ?(moves = moves) x y =
  let line =
    Line.now_at (Line.start ~length:3.) { x; y; heading = 0. } ~deg:0.
  in
  let known =
    Known.start Sv_motion.Loop_delays.on_console line ~ground:[] ~at_ms:t_ms
  in
  let walk = walking ~moves ~want:30. known in
  if turned then Next.turned walk ~at_ms:t_ms else walk

(* 1.25 s from the end point, by 0.75 and 1. *)
let short_of_it = at 0.75 2.
let runs ms = is_some_and (count ms)

let how_long_to_the_end_point _ =
  assert_that (Next.tail_ms short_of_it ~left:0) (runs 1_250);
  assert_that (Next.tail_ms short_of_it ~left:1_100) (runs 1_250);
  assert_that (Next.tail_ms short_of_it ~left:1_101) is_none

let only_after_a_turn _ =
  assert_that (Next.tail_ms (at ~turned:false 0.75 2.) ~left:0) is_none

let not_back_to_it _ =
  assert_that (Next.tail_ms (at 1. 3.) ~left:0) (runs 1_000);
  assert_that (Next.tail_ms (at (-1.) 3.) ~left:0) (runs 1_000);
  assert_that (Next.tail_ms (at 1. 3.1) ~left:0) is_none;
  assert_that (Next.tail_ms (at (-1.) 3.1) ~left:0) is_none

let after_running_past taken (walk : Walk.state) =
  { walk with stretch = Stretch.into_tail walk.stretch ~ms:taken }

let no_longer_than_it_may _ =
  let after taken = Next.tail_ms (after_running_past taken short_of_it) in
  assert_that (after 3_000 ~left:0) (runs 1_000);
  assert_that (after 3_850 ~left:0) (runs 150);
  assert_that (after 3_851 ~left:0) is_none

let asked_for_before_the_moves_end _ =
  let due = Next.tail_due standing in
  assert_that (due short_of_it ~left:160) (is true);
  assert_that (due short_of_it ~left:161) (is false);
  assert_that (due (at ~turned:false 0.75 2.) ~left:0) (is false);
  assert_that (due (at ~moves:[ Moves.still 500 ] 0.75 2.) ~left:0) (is false)

let straight_at_the_end_point _ =
  let walk = Next.tail short_of_it ~ms:1_250 in
  has_turn walk ~deg:(-35.) ~want:(-35.) ~since:t_ms ~asked:is_none;
  assert_that walk.stretch.tail (is true);
  assert_that walk.stretch.tail_left (count 2_750)

let on_past_what_it_passes _ =
  let deg walk = (turn (Next.tail walk ~ms:1_000)).deg in
  let beside (walk : Walk.state) =
    {
      walk with
      known = Known.with_walk walk.known short_of_it.known.walk;
      turn = Batch_turn.wants walk.turn 45.;
    }
  in
  assert_that (deg (beside dodging)) (near 40.);
  assert_that (deg (beside from_the_rock)) (near 40.);
  assert_that (deg (beside escaping)) (near (-35.))

let it_stands_then _ =
  let parts, _ = Stands.runs_then_stands [ ahead 4_000; Moves.still 700 ] in
  let stretch = Stretch.start parts ~ends_facing:0. in
  let walk = Next.onto_stands { dodging with stretch } in
  assert_that (Planned.dodging walk.known.plan) (is false);
  assert_that (turn walk).deg (near 0.);
  assert_that (turn walk).asked_ms is_none;
  assert_that walk.stretch.parts.standing (is true);
  assert_that walk.stretch.parts.runs_ms (count 700)

let suite =
  "next sticks"
  >::: [
         "sticks start a swap after their frame"
         >:: sticks_start_a_swap_after_their_frame;
         "by the turn asked for" >:: by_the_turn_asked_for;
         "by the turn it had" >:: by_the_turn_it_had;
         "the old ones run on" >:: the_old_ones_run_on;
         "what is left after the swap" >:: what_is_left_after_the_swap;
         "the bend is not made twice" >:: the_bend_is_not_made_twice;
         "the whole bend where nothing ran on"
         >:: the_whole_bend_where_nothing_ran_on;
         "known when they start" >:: known_when_they_start;
         "sent as turned" >:: sent_as_turned;
         "known from the frame that asked" >:: known_from_the_frame_that_asked;
         "these are what they say" >:: these_are_what_they_say;
         "a turn under way keeps its way" >:: a_turn_under_way_keeps_its_way;
         "the turn it keeps" >:: the_turn_it_keeps;
         "as well onto a second line" >:: as_well_onto_a_second_line;
         "turned the shorter way round" >:: turned_the_shorter_way_round;
         "the turn the frame asks for" >:: the_turn_the_frame_asks_for;
         "straight along it otherwise" >:: straight_along_it_otherwise;
         "once the escape is over" >:: once_the_escape_is_over;
         "nothing is turned from a stand" >:: nothing_is_turned_from_a_stand;
         "still beside its line" >:: still_beside_its_line;
         "the line is new and the plane is not"
         >:: the_line_is_new_and_the_plane_is_not;
         "the stretch starts over" >:: the_stretch_starts_over;
         "how long to the end point" >:: how_long_to_the_end_point;
         "only after a turn" >:: only_after_a_turn;
         "not back to it" >:: not_back_to_it;
         "no longer than it may" >:: no_longer_than_it_may;
         "asked for before the moves end" >:: asked_for_before_the_moves_end;
         "straight at the end point" >:: straight_at_the_end_point;
         "on past what it passes" >:: on_past_what_it_passes;
         "it stands then" >:: it_stands_then;
       ]

let () = run_test_tt_main suite
