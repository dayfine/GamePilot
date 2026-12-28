(* Sv_dodging.Dodge_sticks: a walk given whole, played in a made-up game. *)
open OUnit2
open Matchers
open Made_up_game
open Made_up_walk

let is want = equal_to ~printer:string_of_bool want
let near = float_equal ~epsilon:0.06

(* Where the estimate has the player at the end. *)
let at_the_end outcome = Estimate.at outcome.estimate ~t_ms:outcome.ended_ms

let ends_at outcome x y =
  let at = at_the_end outcome in
  assert_that at.x (near x);
  assert_that at.y (near y)

(* {1 Its moves} *)

let nothing_in_view _ =
  let walk = ends_ok (walk quiet (given [ ahead 3_000 ])) in
  sends walk [ went 160. (0.00, 1.00) 3000 ];
  says walk [];
  ends_at walk 0. 2.9

let stands_after_it_ran _ =
  let moves = [ ahead 1_000; Sv_motion.Stick_moves.still 2_000 ] in
  let walk = ends_ok (walk quiet (given moves)) in
  sends walk [ went 160. (0.00, 1.00) 1000; went 1320. (0.00, 0.00) 2000 ];
  says walk []

(* A stick pushed until the walk begins is not in its way. *)
let starts_from_a_run _ =
  let before = [ { (ahead 9_000) with x = 1.; y = 0. } ] in
  let estimate = sent ~from_ms:(-2_000.) before standing in
  let walk = ends_ok (walk ~estimate quiet (given [ ahead 3_000 ])) in
  sends walk [ went 160. (0.00, 1.00) 3000 ]

let nothing_left_to_run_still_stands _ =
  let moves = [ ahead 0; Sv_motion.Stick_moves.still 5_000 ] in
  let walk = ends_ok (walk quiet (given moves)) in
  sends walk [ went 160. (0.00, 0.00) 5000 ]

let a_refused_stick_fails _ =
  let walk = walk quiet (given [ { (ahead 3_000) with x = 1.2 } ]) in
  fails walk "stick_refused";
  sends walk []

(* {1 A Pokémon in view} *)

let around_it_and_back _ =
  let walk =
    ends_ok (walk (seen_at 1_000. one_ahead) (given [ ahead 6_000 ]))
  in
  sends walk
    [
      went 160. (0.00, 1.00) 6000;
      went 1220. (0.26, 0.97) 4940;
      went 3080. (-0.17, 0.98) 3138;
      went 5540. (0.00, 1.00) 713;
    ];
  says walk
    [
      "Pokémon dodging: turning 15 deg (0.0 s off the line), 5100 ms left. \
       Believed: 2.0 s ahead -0.2 right.";
      "Pokémon dodging: on the way back at -10 deg (0.4 s off the line), 3298 \
       ms left. No Pokémon believed.";
      "Pokémon dodging: running on along the line at 0 deg (0.1 s off the \
       line), 873 ms left. No Pokémon believed.";
    ];
  assert_that walk.kept (elements_are [ is true; is true; is true ]);
  ends_at walk 0.05 5.89

let no_room_for_it _ =
  let room = Known_after_a_run.room 0.1 0.1 in
  let walk =
    ends_ok (walk (seen_at 1_000. one_ahead) (given ~room [ ahead 6_000 ]))
  in
  sends walk [ went 160. (0.00, 1.00) 6000 ]

(* The moves are over before it is back: the last of them that ran is held on,
   without its camera. *)
let on_past_the_end_of_a_detour _ =
  let moves =
    [
      ahead 1_500;
      { (ahead ~camera:(0., 0.3) 1_000) with y = 0.9 };
      { (ahead 160) with y = 0.1 };
      Sv_motion.Stick_moves.still 400;
    ]
  in
  let walk = ends_ok (walk (seen_at 1_000. one_ahead) (given moves)) in
  sends walk
    [
      went 160. (0.00, 1.00) 2660;
      went 1220. (0.26, 0.97) 1600;
      went 2880. (-0.87, 0.23) 372;
      went 3412. (0.00, 0.00) 400;
    ];
  says walk
    [
      "Pokémon dodging: turning 15 deg (0.0 s off the line), 1760 ms left. \
       Believed: 2.0 s ahead -0.2 right.";
      "Pokémon dodging: 372 ms more to finish the detour (0.4 s off the line).";
    ];
  assert_that (List.map (fun b -> snd b.camera) walk.batches) (each (near 0.))

(* No frame came late enough to ask for the run past the end. *)
let on_past_the_end_without_a_frame _ =
  let script =
    { (seen_at 1_000. one_ahead) with gone = (fun t_ms -> t_ms > 2_450.) }
  in
  let walk = ends_ok (walk script (given [ ahead 2_500 ])) in
  sends walk
    [
      went 160. (0.00, 1.00) 2500;
      went 1220. (0.26, 0.97) 1440;
      went 2820. (0.26, 0.97) 397;
    ]

(* Turned back in the slow part at its end, which alone moves the player too
   little: the part it ran just before is held on. *)
let on_past_a_slow_end_it_was_turned_in _ =
  let moves =
    [
      { (ahead 1_400) with x = 0.5; y = 0.87 };
      ahead 600;
      { (ahead 1_200) with y = 0.1 };
    ]
  in
  let walk = ends_ok (walk (seen_at 1_000. one_ahead) (given moves)) in
  sends walk
    [
      went 160. (0.50, 0.87) 3200;
      went 1220. (0.71, 0.71) 2140;
      went 1780. (0.71, 0.71) 1594;
      went 2340. (-0.07, 0.07) 1152;
      went 3652. (-0.94, 0.34) 437;
      went 3912. (-0.71, 0.71) 177;
    ]

(* With no frame to ask for more, it is over once it ran out. *)
let past_the_end_only_once _ =
  let script =
    { (seen_at 800. (certain 1. 0.2)) with gone = (fun t_ms -> t_ms > 2_050.) }
  in
  let walk = ends_ok (walk script (given [ ahead 1_600 ])) in
  sends walk
    [
      went 160. (0.00, 1.00) 1600;
      went 1020. (-0.50, 0.87) 740;
      went 1880. (-0.50, 0.87) 323;
    ]

let from_one_that_noticed _ =
  let things =
    shows
      {
        Known_after_a_run.nothing_seen with
        alert =
          Some { bearing_deg = 0.; under = Some { ahead = 2.; side = 0. } };
      }
  in
  let walk = ends_ok (walk (seen_at 1_000. things) (given [ ahead 6_000 ])) in
  says walk
    [
      "Pokémon dodging: a Pokémon noticed us, running from it at -45 deg (0.0 \
       s off the line), 5100 ms left. No Pokémon believed.";
      "Pokémon dodging: a Pokémon noticed us, running from it at 0 deg (-0.6 s \
       off the line), 4304 ms left. No Pokémon believed.";
      "Pokémon dodging: on the way back at 15 deg (-0.7 s off the line), 3744 \
       ms left. No Pokémon believed.";
      "Pokémon dodging: running on along the line at 0 deg (-0.1 s off the \
       line), 977 ms left. No Pokémon believed.";
    ]

(* {1 What comes up} *)

let for_3_s = given [ ahead 3_000 ]

let on_after_a_battle _ =
  let walk = ends_ok (walk (stops_at [ over 1_000. ]) for_3_s) in
  sends walk [ went 160. (0.00, 1.00) 3000; went 1320. (0.00, 1.00) 2100 ];
  says walk [ "Pokémon dodging: going on after a wild battle, 2100 ms left." ];
  (* It ran 0.9 s, stood, and set off again, 0.1 s slow to. *)
  ends_at walk 0. 2.9;
  assert_that
    (Estimate.tilt walk.estimate ~t_ms:walk.ended_ms)
    (near
       (Estimate.tilt
          (Estimate.battle_over standing ~t_ms:1_060.)
          ~t_ms:walk.ended_ms))

let on_after_a_dialog _ =
  let walk = ends_ok (walk (stops_at [ calm 1_000. ]) for_3_s) in
  sends walk [ went 160. (0.00, 1.00) 3000; went 1320. (0.00, 1.00) 2100 ];
  says walk [ "Pokémon dodging: resuming after unheld dialog, 2100 ms left." ];
  ends_at walk 0. 2.9;
  assert_that
    (Estimate.tilt walk.estimate ~t_ms:walk.ended_ms)
    (near Estimate.lowered_tilt)

let ends_with_a_story _ =
  List.iter
    (fun came ->
      let walk = ends_ok (walk (stops_at [ (1_000., Ok came) ]) for_3_s) in
      sends walk [ went 160. (0.00, 1.00) 3000 ])
    [ Interrupt.Talk_started; Interrupt.Battle_started ]

(* It does not stand first. *)
let a_story_at_its_end _ =
  let script = stops_at [ (1_160., Ok Interrupt.Battle_started) ] in
  let moves = [ ahead 1_000; Sv_motion.Stick_moves.still 2_000 ] in
  let walk = ends_ok (walk script (given moves)) in
  sends walk [ went 160. (0.00, 1.00) 1000 ]

let a_check_that_fails _ =
  let cause = failed "fainted" "all did" in
  let walk = walk (stops_at [ (1_000., Error cause) ]) for_3_s in
  fails walk "fainted"

(* With none of its moves left it only stands. *)
let comes_up_at_its_end _ =
  let moves = [ ahead 1_000; Sv_motion.Stick_moves.still 2_000 ] in
  List.iter
    (fun stop ->
      let walk = ends_ok (walk (stops_at [ stop ]) (given moves)) in
      sends walk [ went 160. (0.00, 1.00) 1000; went 1420. (0.00, 0.00) 2000 ];
      says walk [])
    [ over 1_160.; calm 1_160. ]

(* The battle set the camera level, and counts. *)
let a_battle_at_its_end_is_told _ =
  let moves = given [ ahead 2_000; Sv_motion.Stick_moves.still 500 ] in
  let at_its_end = walk (stops_at [ over 2_160. ]) moves |> ends_ok in
  assert_that
    (Estimate.tilt at_its_end.estimate ~t_ms:at_its_end.ended_ms)
    (near
       (Estimate.tilt
          (Estimate.battle_over standing ~t_ms:2_260.)
          ~t_ms:at_its_end.ended_ms))

let the_fourth_battle_fails _ =
  let three = [ over 1_500.; over 2_000.; over 2_500. ] in
  let dialogs = [ calm 500.; calm 1_000. ] in
  let moves = given [ ahead 6_000 ] in
  ignore (ends_ok (walk (stops_at (dialogs @ three)) moves));
  let walk = walk (stops_at (three @ [ over 3_000. ])) moves in
  fails walk "leg_interrupted" ~saying:"3 wild battles";
  assert_that walk.batches (size_is 4)

let the_fourth_fails_at_the_end_too _ =
  let three = [ over 500.; over 1_000.; over 1_500. ] in
  let moves = given [ ahead 3_000 ] in
  let last = List.nth (ends_ok (walk (stops_at three) moves)).batches 3 in
  let at_the_end = over (last.at_ms +. float_of_int last.ms) in
  let walk = walk (stops_at (three @ [ at_the_end ])) moves in
  fails walk "leg_interrupted";
  assert_that walk.batches (size_is 4)

(* The one that came at the end of its run is the first of them. *)
let the_fourth_fails_as_it_stands _ =
  let moves = given [ ahead 1_000; Sv_motion.Stick_moves.still 20_000 ] in
  let standing = [ over 3_000.; over 4_000.; over 5_000. ] in
  let walk = walk (stops_at (over 1_160. :: standing)) moves in
  fails walk "leg_interrupted"

(* {1 The overworld goes} *)

let gone_between from_ms to_ms =
  { quiet with gone = (fun t_ms -> t_ms > from_ms && t_ms < to_ms) }

let run_then_stand = given [ ahead 1_000; Sv_motion.Stick_moves.still 500 ]

(* It is waited for once the pictures lacked it for over 300 ms. *)
let waits_for_what_opens _ =
  let walk = ends_ok (walk (gone_between 800. 41_400.) run_then_stand) in
  assert_that walk.waits
    (elements_are [ equal_to ~printer:string_of_int 40_000 ]);
  sends walk [ went 160. (0.00, 1.00) 1000; went 41480. (0.00, 0.00) 500 ];
  let shortly =
    ends_ok (Made_up_game.walk (gone_between 900. 1_200.) run_then_stand)
  in
  assert_that shortly.waits is_empty;
  (* It ended between two frames, 350 ms after the last picture. *)
  let longer =
    ends_ok
      (Made_up_game.walk
         (gone_between 900. 41_400.)
         (given [ ahead 1_050; Sv_motion.Stick_moves.still 500 ]))
  in
  sends longer [ went 160. (0.00, 1.00) 1050; went 41530. (0.00, 0.00) 500 ]

let waits_until_it_is_back _ =
  let walk = ends_ok (walk (gone_between 800. 3_000.) run_then_stand) in
  sends walk [ went 160. (0.00, 1.00) 1000; went 3180. (0.00, 0.00) 500 ]

(* What was left at the last picture of the overworld is run then. *)
let a_battle_opens_as_it_ends _ =
  let script = { (gone_between 800. 5_000.) with stops = [ over 5_000. ] } in
  let walk = ends_ok (walk script (given [ ahead 1_000 ])) in
  sends walk [ went 160. (0.00, 1.00) 1000; went 5280. (0.00, 1.00) 400 ];
  says walk [ "Pokémon dodging: going on after a wild battle, 400 ms left." ];
  (* It ran 0.6 s up to there, then the rest, 0.1 s slow to set off. *)
  ends_at walk 0. 0.9

(* It was never seen to run. *)
let a_battle_before_any_picture _ =
  let script = { (gone_between 0. 5_000.) with stops = [ over 5_000. ] } in
  let walk = ends_ok (walk script (given [ ahead 1_000 ])) in
  sends walk [ went 160. (0.00, 1.00) 1000; went 5280. (0.00, 1.00) 1000 ];
  ends_at walk 0. 0.9;
  (* What an earlier batch ran still counts: 0.4 s, then the rest. *)
  let script =
    { (gone_between 700. 5_000.) with stops = [ over 500.; over 5_000. ] }
  in
  let later = ends_ok (Made_up_game.walk script (given [ ahead 2_000 ])) in
  assert_that later.batches (size_is 3);
  ends_at later 0. 1.9

let () =
  run_test_tt_main
    ("Dodge_sticks"
    >::: [
           "nothing in view" >:: nothing_in_view;
           "it stands after it ran" >:: stands_after_it_ran;
           "nothing left to run: it still stands"
           >:: nothing_left_to_run_still_stands;
           "it starts from a run" >:: starts_from_a_run;
           "a refused stick fails" >:: a_refused_stick_fails;
           "around a Pokémon and back" >:: around_it_and_back;
           "no room for a dodge" >:: no_room_for_it;
           "on past the end of a detour" >:: on_past_the_end_of_a_detour;
           "on past the end without a frame" >:: on_past_the_end_without_a_frame;
           "on past a slow end it was turned in"
           >:: on_past_a_slow_end_it_was_turned_in;
           "past the end only once" >:: past_the_end_only_once;
           "from one that noticed it" >:: from_one_that_noticed;
           "on after a battle" >:: on_after_a_battle;
           "on after a dialog" >:: on_after_a_dialog;
           "it ends with a story" >:: ends_with_a_story;
           "a story at its end" >:: a_story_at_its_end;
           "a check that fails" >:: a_check_that_fails;
           "something comes up at its end" >:: comes_up_at_its_end;
           "a battle at its end is told" >:: a_battle_at_its_end_is_told;
           "the fourth battle fails" >:: the_fourth_battle_fails;
           "the fourth fails at the end too" >:: the_fourth_fails_at_the_end_too;
           "the fourth fails as it stands" >:: the_fourth_fails_as_it_stands;
           "it waits for what opens" >:: waits_for_what_opens;
           "it waits until the overworld is back" >:: waits_until_it_is_back;
           "a battle opens as it ends" >:: a_battle_opens_as_it_ends;
           "a battle before any picture" >:: a_battle_before_any_picture;
         ])
