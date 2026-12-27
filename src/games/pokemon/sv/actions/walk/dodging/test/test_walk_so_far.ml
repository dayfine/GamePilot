(* What a walk by places knows of itself (Sv_dodging.Walk_so_far), on made-up
   sticks and places. The player runs 1 a second, from 1 s on. *)
open OUnit2
open Matchers
open Made_up_walk

type pose = Sv_motion.Goal_walk.pose = { x : float; y : float; heading : float }
[@@deriving test_matcher, show]

let near = float_equal ~epsilon:0.02
let at x y heading = match_pose ~x:(near x) ~y:(near y) ~heading:(near heading)

module So_far = Sv_dodging.Walk_so_far

type laid = So_far.laid = { start_ms : float; from : pose; by_count : bool }
[@@deriving show]

let is_bool = equal_to ~printer:string_of_bool
let is_int = equal_to ~printer:string_of_int
let is_bools = equal_to ~printer:[%show: bool list]

module Progress = Sv_place.Route_progress

let places : Sv_rules.Goal_route.point list =
  [ { x = 0.; y = 3. }; { x = 0.; y = 6. }; { x = 0.; y = 30. } ]

let running = sent [ ahead 60_000 ] standing
let start estimate = So_far.start places estimate ~t_ms:1_200.

let picture ?(x = 0.) ?(heading = 0.) ~y taken_ms :
    Sv_place.Place_belief.picture =
  { taken_ms; read_ms = taken_ms +. 300.; place = { x; y; heading } }

let standing_there : pose = { x = 0.; y = 0.; heading = 0. }
let behind (t : So_far.t) = Progress.behind t.progress

let from_its_first_sticks_on _ =
  let begun = start running in
  assert_that begun.asked_ms (float_equal 1_000.);
  assert_that begun.placed_ms (float_equal 1_000.);
  assert_that (behind begun) (is_int 0);
  assert_that begun.laid is_none;
  assert_that begun.past_ms is_none;
  assert_that begun.settled_ms is_none;
  let unsent = start standing in
  assert_that unsent.asked_ms (float_equal 1_200.);
  assert_that unsent.placed_ms (float_equal 1_200.)

(* At 5 s the player is due at 3.9, just past the first place. *)
let a_place_where_it_was_due_is_believed _ =
  let t, estimate, believed =
    So_far.look (start running) running (picture ~x:0.3 ~y:3.9 5_000.)
  in
  assert_that believed (is_bool true);
  assert_that (behind t) (is_int 1);
  assert_that t.placed_ms (float_equal 5_000.);
  assert_that (Estimate.at estimate ~t_ms:5_000.) (at 0.3 3.9 0.)

(* 2.5 beside where it was due: too far while the walk runs, near enough for the
   first place after a flee. *)
let beside = picture ~x:2.5 ~y:3.9 5_000.

let a_place_beside_it_is_doubted _ =
  let t, estimate, believed = So_far.look (start running) running beside in
  assert_that believed (is_bool false);
  assert_that (behind t) (is_int 0);
  assert_that t.placed_ms (float_equal 1_000.);
  assert_that (Estimate.at estimate ~t_ms:5_000.) (at 0. 3.9 0.)

(* The second agrees with the doubted one before it: the doubt must be kept. *)
let but_believed_when_more_agree _ =
  let look (t, estimate, _) taken_ms =
    let y = (taken_ms -. 1_100.) /. 1_000. in
    So_far.look t estimate (picture ~x:2.5 ~y taken_ms)
  in
  let looks = [ 5_000.; 5_300.; 5_600.; 5_900.; 6_200. ] in
  let t, estimate, believed =
    List.fold_left look (start running, running, false) looks
  in
  assert_that believed (is_bool true);
  assert_that t.placed_ms (float_equal 6_200.);
  assert_that (Estimate.at estimate ~t_ms:6_200.) (at 2.5 5.1 0.)

let what_a_look_keeps _ =
  let laid : So_far.laid =
    { start_ms = 4_000.; from = standing_there; by_count = true }
  in
  let begun =
    { (start running) with laid = Some laid; past_ms = Some 4_500. }
  in
  let t, _, _ = So_far.look begun running (picture ~y:3.9 5_000.) in
  assert_that t.asked_ms (float_equal 1_000.);
  assert_that t.laid (is_some_and (equal_to ~printer:show_laid laid));
  assert_that t.past_ms (is_some_and (float_equal 4_500.))

let fled = { (start running) with settled_ms = Some 4_000. }

let but_believed_after_a_flee _ =
  let t, estimate, believed = So_far.look fled running beside in
  assert_that believed (is_bool true);
  assert_that t.settled_ms is_none;
  assert_that (behind t) (is_int 1);
  assert_that (Estimate.at estimate ~t_ms:5_000.) (at 2.5 3.9 0.)

(* 2.8 behind where the player was when the picture was taken, 3.1 behind where
   they are when it is read. *)
let judged_by_when_it_was_taken _ =
  let _, _, believed = So_far.look fled running (picture ~y:1.1 5_000.) in
  assert_that believed (is_bool true)

let not_any_place_after_a_flee _ =
  let far = picture ~x:4. ~y:3.9 5_000. in
  let t, _, believed = So_far.look fled running far in
  assert_that believed (is_bool false);
  assert_that t.settled_ms (is_some_and (float_equal 4_000.))

let pictures_from_too_soon _ =
  let soon t taken_ms = So_far.too_soon t (picture ~y:0. taken_ms) in
  let placed = { (start running) with placed_ms = 3_000. } in
  assert_that
    (List.map (soon placed) [ 2_999.; 3_000. ])
    (is_bools [ true; false ]);
  let fled = { placed with settled_ms = Some 4_000. } in
  assert_that
    (List.map (soon fled) [ 3_500.; 3_999.; 4_000. ])
    (is_bools [ true; true; false ])

(* {1 A flee} *)

(* Let go at 9 s in a battle, after 8 of running, the stick pushed again from
   11 s on. *)
let after_a_battle =
  sent ~from_ms:11_000. [ ahead 60_000 ] (Estimate.let_go running ~at_ms:9_000.)

let past_both =
  let there : Sv_motion.Goal_walk.pose = { x = 0.; y = 7.; heading = 0. } in
  let t = start running in
  {
    t with
    progress = Progress.moved t.progress there;
    laid = Some { start_ms = 8_000.; from = standing_there; by_count = true };
    past_ms = Some 8_500.;
  }

let set_down ?in_battle ?(asked_ms = 8_000.) ?(sticks = after_a_battle) () =
  So_far.landed { past_both with asked_ms } sticks ~in_battle ~t_ms:12_000.

(* 3.3 back and 1.2 to the right of 8, there when the stick was pushed again. *)
let told_from_the_count _ =
  let landing, estimate, t = set_down () in
  assert_that landing.place (at 1.2 4.7 0.);
  assert_that (Estimate.at estimate ~t_ms:11_000.) (at 1.2 4.7 0.);
  assert_that estimate
    (equal_to
       (Estimate.set_down after_a_battle ~error:2. ~t_ms:11_000. landing.place));
  assert_that t.asked_ms (float_equal 12_000.);
  assert_that t.placed_ms (float_equal 11_000.);
  assert_that t.settled_ms (is_some_and (float_equal 12_250.));
  assert_that t.laid is_none;
  assert_that t.past_ms is_none

(* The second place, at 6, is ahead again. *)
let a_place_passed_is_ahead_again _ =
  let _, _, t = set_down () in
  assert_that (behind past_both) (is_int 2);
  assert_that (behind t) (is_int 1)

let told_from_the_battle _ =
  let in_battle : Sv_motion.Goal_walk.pose =
    { x = 1.; y = 6.5; heading = 9. }
  in
  let landing, estimate, t = set_down ~in_battle () in
  assert_that landing.place (equal_to ~printer:show_pose in_battle);
  assert_that estimate
    (equal_to
       (Estimate.set_down after_a_battle ~error:1.5 ~t_ms:11_000. in_battle));
  assert_that (behind t) (is_int 2)

(* The battle's camera cannot have been there. *)
let a_battle_too_far_off_is_not_believed _ =
  let in_battle : Sv_motion.Goal_walk.pose =
    { x = 20.; y = 6.5; heading = 0. }
  in
  assert_that (set_down ~in_battle ()) (equal_to (set_down ()))

(* A stop from before the last picture is not this battle's. *)
let not_an_earlier_stop _ =
  let _, _, t = set_down ~asked_ms:11_500. () in
  assert_that t.placed_ms (float_equal 12_000.)

let still_let_go _ =
  let sticks = Estimate.let_go running ~at_ms:9_000. in
  let _, _, t = set_down ~sticks () in
  assert_that t.placed_ms (float_equal 12_000.)

let the_last_way_may_be_changed _ =
  let changed = So_far.may_change_at_once past_both in
  assert_that changed.laid
    (is_some_and
       (equal_to ~printer:show_laid
          {
            start_ms = Float.neg_infinity;
            from = standing_there;
            by_count = true;
          }));
  assert_that { changed with laid = past_both.laid } (equal_to past_both);
  assert_that (So_far.may_change_at_once fled) (equal_to fled)

let () =
  run_test_tt_main
    ("walk so far"
    >::: [
           "from its first sticks on" >:: from_its_first_sticks_on;
           "a place where it was due is believed"
           >:: a_place_where_it_was_due_is_believed;
           "a place beside it is doubted" >:: a_place_beside_it_is_doubted;
           "but believed when more agree" >:: but_believed_when_more_agree;
           "what a look keeps" >:: what_a_look_keeps;
           "but believed after a flee" >:: but_believed_after_a_flee;
           "judged by when it was taken" >:: judged_by_when_it_was_taken;
           "not any place after a flee" >:: not_any_place_after_a_flee;
           "pictures from too soon" >:: pictures_from_too_soon;
           "told from the count" >:: told_from_the_count;
           "a place passed is ahead again" >:: a_place_passed_is_ahead_again;
           "told from the battle" >:: told_from_the_battle;
           "a battle too far off is not believed"
           >:: a_battle_too_far_off_is_not_believed;
           "not an earlier stop" >:: not_an_earlier_stop;
           "still let go" >:: still_let_go;
           "the last way may be changed" >:: the_last_way_may_be_changed;
         ])
