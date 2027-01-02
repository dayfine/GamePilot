(* Turn_from_wall over Visual_stall, as Wall_turn keeps them. The recorded
   readings are the two ground bands' motion in the pictures of two of our own
   console walks; speeds are in pictures a second. The other readings are made
   up. *)
open OUnit2
open Matchers
module Stall = Sv_avoid.Visual_stall
module Turn = Sv_avoid.Turn_from_wall
module Wall = Sv_avoid.Wall_turn

(* A frame's time, and each band's speed and response. *)
type reading = float * (float * float) * (float * float)

(* Running until 49.7 s, then pressed on a boulder. *)
let onto_a_boulder : reading list =
  [
    (49050., (0.0009, 0.58), (0.0020, 0.34));
    (49300., (0.3092, 0.15), (0.0046, 0.34));
    (49500., (0.3362, 0.14), (0.0040, 0.33));
    (49740., (0.0012, 0.68), (0.0017, 0.46));
    (49940., (0.0003, 0.63), (0.0003, 0.41));
    (50140., (0.0011, 1.00), (0.0030, 1.00));
    (50350., (0.0003, 1.00), (0.0008, 1.00));
    (50620., (0.0003, 0.99), (0.0013, 1.00));
    (50820., (0.0004, 0.87), (0.0003, 1.00));
    (51030., (0.0002, 0.76), (0.0003, 1.00));
    (51280., (0.0005, 0.85), (0.0000, 1.00));
  ]

(* Running over dark grass, a friend's subtitles over the left band. *)
let under_subtitles : reading list =
  [
    (121160., (0.0049, 0.23), (0.0014, 0.39));
    (121420., (0.0016, 0.40), (0.0015, 0.57));
    (121620., (0.0005, 0.65), (0.0027, 0.53));
    (121840., (0.0004, 0.82), (0.0019, 0.48));
    (122080., (0.0008, 0.87), (0.0008, 0.53));
    (122280., (0.0004, 0.93), (0.0009, 0.46));
    (122550., (0.0008, 0.95), (0.0005, 0.53));
    (122750., (0.0478, 0.16), (0.0023, 0.43));
  ]

let bands (left, right) : Stall.bands =
  let band (speed_per_s, response) = Some { Stall.speed_per_s; response } in
  { left = band left; right = band right }

(* Each frame's time and the turn after it. *)
let turns ?(steering = fun _ -> Turn.Own) ?(restarted = 0.)
    ?(beside = fun _ -> Sv_rules.Route_legs.nothing_beside) readings =
  let frame (wall, seen) (t_ms, left, right) =
    let wall =
      Wall.look wall (beside t_ms) ~restarted ~t_ms ~camera_turns:false
        (steering t_ms)
        (bands (left, right))
    in
    let deg = Option.value (Wall.deg wall ~restarted) ~default:0. in
    (wall, (t_ms, deg) :: seen)
  in
  let _, seen = List.fold_left frame (Wall.start, []) readings in
  List.rev seen

let turn_at (t_ms, deg) = pair (float_equal t_ms) (float_equal deg)

(* The times at which the turn changes, and to what. *)
let changes seen =
  let step (last, out) (t_ms, deg) =
    if Float.equal last deg then (last, out) else (deg, (t_ms, deg) :: out)
  in
  List.rev (snd (List.fold_left step (0., []) seen))

let frames ~from_ms ~to_ms bands : reading list =
  List.init
    (((to_ms - from_ms) / 200) + 1)
    (fun i -> (float_of_int (from_ms + (i * 200)), bands, bands))

let still = (0.0003, 0.99)
let running = (0.2, 0.2)

let test_turns_off_a_boulder _ =
  assert_that
    (changes (turns onto_a_boulder))
    (elements_are [ turn_at (51280., 120.) ])

let test_runs_on_under_subtitles _ =
  assert_that (changes (turns under_subtitles)) is_empty

let test_no_turn_while_something_else_steers _ =
  let steering _ = Turn.Elsewhere in
  assert_that (changes (turns ~steering onto_a_boulder)) is_empty

(* Held from the start, in a dodge until 1.6 s: the dodge is not turned, and the
   walk's own sticks are on their first frame. *)
let test_held_through_a_dodge _ =
  let steering t_ms = if t_ms < 1700. then Turn.Dodge else Turn.Own in
  assert_that
    (changes (turns ~steering (frames ~from_ms:0 ~to_ms:2000 still)))
    (elements_are [ turn_at (1800., 120.) ])

(* Cavern walk of ours: running, the left band reads as still and the right one
   not; in the dodge that says nothing, and after it takes its 2 s again. *)
let test_one_side_still_in_a_dodge_is_no_wall _ =
  let one_side t_ms = (t_ms, (0.003, 0.95), (0.05, 0.45)) in
  let every ms =
    List.init ((ms / 200) + 1) (fun i -> one_side (float_of_int (i * 200)))
  in
  let steering t_ms =
    if t_ms > 700. && t_ms < 1700. then Turn.Dodge else Turn.Own
  in
  assert_that (changes (turns ~steering (every 3600))) is_empty;
  assert_that
    (changes (turns ~steering (every 3800)))
    (elements_are [ turn_at (3800., 120.) ])

(* The dodge ends the turn, and has a second of its own from its next frame:
   on its first one the ground still tells of the turn. *)
let test_a_dodge_ends_a_turn_and_is_held_up_anew _ =
  let steering t_ms =
    if t_ms > 1500. && t_ms < 1900. then Turn.Dodge else Turn.Own
  in
  assert_that
    (changes (turns ~steering (frames ~from_ms:0 ~to_ms:2800 still)))
    (elements_are
       (List.map turn_at [ (1000., 120.); (1600., 0.); (2800., -120.) ]))

(* A still scene, 0.6 s of running, then one frame that looks locked. *)
let test_a_still_scene_before_a_run_is_no_wall _ =
  let steering t_ms = if t_ms < 1100. then Turn.Elsewhere else Turn.Own in
  let readings =
    frames ~from_ms:0 ~to_ms:1000 still
    @ frames ~from_ms:1200 ~to_ms:1600 running
    @ frames ~from_ms:1800 ~to_ms:1800 still
    @ frames ~from_ms:2000 ~to_ms:2200 running
    @ frames ~from_ms:2400 ~to_ms:2400 still
  in
  assert_that (changes (turns ~steering readings)) is_empty

let test_a_still_menu_is_no_wall _ =
  let steering t_ms = if t_ms < 5000. then Turn.Elsewhere else Turn.Own in
  let menu_then_run =
    frames ~from_ms:0 ~to_ms:5400 still
    @ frames ~from_ms:5600 ~to_ms:8000 running
  in
  assert_that (changes (turns ~steering menu_then_run)) is_empty

let test_the_dodge_ends_a_turn _ =
  let steering t_ms = if t_ms < 1500. then Turn.Own else Turn.Dodge in
  assert_that
    (changes (turns ~steering (frames ~from_ms:0 ~to_ms:2000 still)))
    (elements_are (List.map turn_at [ (1000., 120.); (1600., 0.) ]))

(* From 1 s to 2.5 s it turns, though cut short at 1.6 s by a dodge: a stall
   within 6 s of that end is the same wall's. *)
let test_a_turn_cut_short_was_one_too _ =
  let steering t_ms =
    if t_ms >= 1500. && t_ms < 1900. then Turn.Dodge else Turn.Own
  in
  let stalled_again_at ms =
    let frames =
      frames ~from_ms:0 ~to_ms:1000 still
      @ frames ~from_ms:1200 ~to_ms:(ms - 1200) running
      @ frames ~from_ms:(ms - 1000) ~to_ms:ms still
    in
    changes (turns ~steering frames)
  in
  let first = [ (1000., 120.); (1600., 0.) ] in
  assert_that (stalled_again_at 7600)
    (elements_are (List.map turn_at (first @ [ (7600., -120.) ])));
  assert_that (stalled_again_at 7800)
    (elements_are (List.map turn_at (first @ [ (7800., 120.) ])))

(* A dodge after the turn is over does not make the turn end later. *)
let test_a_later_dodge_does_not_move_its_end _ =
  let steering t_ms =
    if t_ms >= 4000. && t_ms < 4500. then Turn.Dodge else Turn.Own
  in
  let frames =
    frames ~from_ms:0 ~to_ms:1000 still
    @ frames ~from_ms:1200 ~to_ms:7400 running
    @ frames ~from_ms:7600 ~to_ms:8600 still
  in
  assert_that
    (changes (turns ~steering frames))
    (elements_are
       (List.map turn_at [ (1000., 120.); (2600., 0.); (8600., 120.) ]))

(* Still again since 1.8 s, in the turn: its own stick, back from 2.6 s, has a
   second of its own. *)
let test_after_a_turn_its_own_stick_has_a_second _ =
  let seen =
    turns
      (frames ~from_ms:0 ~to_ms:1000 still
      @ frames ~from_ms:1200 ~to_ms:1600 running
      @ frames ~from_ms:1800 ~to_ms:3600 still)
  in
  assert_that (changes seen)
    (elements_are
       (List.map turn_at [ (1000., 120.); (2600., 0.); (3600., -120.) ]))

let test_loose_again_it_runs_on_as_before _ =
  let seen =
    turns
      (frames ~from_ms:0 ~to_ms:1000 still
      @ frames ~from_ms:1200 ~to_ms:4000 running)
  in
  assert_that (changes seen)
    (elements_are (List.map turn_at [ (1000., 120.); (2600., 0.) ]))

let test_still_held_it_tries_the_other_side_for_longer _ =
  let seen = turns (frames ~from_ms:0 ~to_ms:3000 still) in
  assert_that (changes seen)
    (elements_are
       (List.map turn_at [ (1000., 120.); (2000., -120.); (3000., 120.) ]));
  let third_turn_then_loose =
    turns
      (frames ~from_ms:0 ~to_ms:3000 still
      @ frames ~from_ms:3200 ~to_ms:9000 running)
  in
  assert_that (List.nth (changes third_turn_then_loose) 3) (turn_at (7600., 0.))

(* Two walls one after the other: held for 2 s at the first, and again from
   13.2 s. [beside] says what each time has beside the way. *)
let at_another_wall ?beside () =
  changes
    (turns ?beside
       (frames ~from_ms:0 ~to_ms:2000 still
       @ frames ~from_ms:2200 ~to_ms:13_000 running
       @ frames ~from_ms:13_200 ~to_ms:15_400 still))

let first_wall = [ (1000., 120.); (2000., -120.); (5000., 0.) ]

let test_another_wall_on_the_side_that_was_open _ =
  assert_that (at_another_wall ())
    (elements_are
       (List.map turn_at (first_wall @ [ (14_200., -120.); (15_200., 120.) ])))

(* No wall is named at the first one, where the last turn goes left. *)
let wall_on_the_left_from ms t_ms : Sv_rules.Route_legs.beside =
  { left = (if t_ms >= ms then Some Wall else None); right = None }

(* A wall on one side of the way decides before the last turn's side does; walls
   on both do not. *)
let test_another_wall_with_one_beside_the_way _ =
  assert_that
    (at_another_wall ~beside:(wall_on_the_left_from 10_000.) ())
    (elements_are
       (List.map turn_at (first_wall @ [ (14_200., 120.); (15_200., 180.) ])));
  assert_that
    (at_another_wall
       ~beside:(fun _ -> { left = Some Wall; right = Some Wall })
       ())
    (elements_are
       (List.map turn_at (first_wall @ [ (14_200., -120.); (15_200., 120.) ])))

let test_another_wall_starts_over _ =
  let seen =
    turns
      (frames ~from_ms:0 ~to_ms:1000 still
      @ frames ~from_ms:1200 ~to_ms:9000 running
      @ frames ~from_ms:9200 ~to_ms:10400 still)
  in
  assert_that (changes seen)
    (elements_are
       (List.map turn_at [ (1000., 120.); (2600., 0.); (10200., 120.) ]))

(* The first turn ended at 2.5 s. A stall within 6 s of that is the same wall's,
   and the other side is tried; a later one is another's. *)
let test_how_long_a_wall_is_the_same _ =
  let stalled_again_at ms =
    let seen =
      turns
        (frames ~from_ms:0 ~to_ms:1000 still
        @ frames ~from_ms:1200 ~to_ms:(ms - 1200) running
        @ frames ~from_ms:(ms - 1000) ~to_ms:ms still)
    in
    changes seen
  in
  let first = [ (1000., 120.); (2600., 0.) ] in
  assert_that (stalled_again_at 8400)
    (elements_are (List.map turn_at (first @ [ (8400., -120.) ])));
  assert_that (stalled_again_at 8600)
    (elements_are (List.map turn_at (first @ [ (8600., 120.) ])))

(* The fourth turn, from 4 s, is no longer than the third: 4.5 s. *)
let test_no_turn_longer_than_three_first_ones _ =
  let seen =
    turns
      (frames ~from_ms:0 ~to_ms:4000 still
      @ frames ~from_ms:4200 ~to_ms:12_000 running)
  in
  assert_that (List.nth (changes seen) 4) (turn_at (8600., 0.))

(* The turns with each side of the way so named: held for 3 s, or
   [held_ms], then loose. *)
let held_between ?(held_ms = 3000) ?restarted left right =
  let beside : Sv_rules.Route_legs.beside = { left; right } in
  changes
    (turns ?restarted
       ~beside:(fun _ -> beside)
       (frames ~from_ms:0 ~to_ms:held_ms still
       @ frames ~from_ms:(held_ms + 200) ~to_ms:10_000 running))

let right_left_right =
  [ (1000., 120.); (2000., -120.); (3000., 120.); (7600., 0.) ]

(* Each turn is held up: the second and the third first go straight back, and
   the third goes aside for 4.5 s. *)
let held_in_two_turns_ms = 3800

let always deg =
  [
    (1000., deg);
    (2000., 180.);
    (2800., deg);
    (3800., 180.);
    (4600., deg);
    (9200., 0.);
  ]

let always_left = always (-120.)
let always_right = always 120.
let turns_are expected = elements_are (List.map turn_at expected)

let test_never_toward_a_wall_on_one_side _ =
  assert_that
    (held_between ~held_ms:held_in_two_turns_ms None (Some Wall))
    (turns_are always_left);
  assert_that
    (held_between ~held_ms:held_in_two_turns_ms (Some Wall) None)
    (turns_are always_right);
  assert_that
    (held_between (Some Wall) (Some Wall))
    (turns_are right_left_right);
  assert_that (held_between None (Some Fence)) (turns_are right_left_right)

(* With a wall on the right alone. *)
let beside_a_wall ?steering readings =
  let beside : Sv_rules.Route_legs.beside =
    { left = None; right = Some Wall }
  in
  changes (turns ?steering ~beside:(fun _ -> beside) readings)

(* The first turn gets it loose; the wall is met again right after it. *)
let test_straight_back_only_from_a_turn _ =
  assert_that
    (beside_a_wall
       (frames ~from_ms:0 ~to_ms:1000 still
       @ frames ~from_ms:1200 ~to_ms:2400 running
       @ frames ~from_ms:2600 ~to_ms:3600 still
       @ frames ~from_ms:3800 ~to_ms:8000 running))
    (turns_are [ (1000., -120.); (2600., 0.); (3600., -120.); (6600., 0.) ])

let test_nothing_after_a_run_back_cut_short _ =
  let cut_by other t_ms =
    if t_ms > 2100. && t_ms < 2700. then other else Turn.Own
  in
  let readings =
    frames ~from_ms:0 ~to_ms:2000 still
    @ frames ~from_ms:2200 ~to_ms:6000 running
  in
  List.iter
    (fun other ->
      assert_that
        (beside_a_wall ~steering:(cut_by other) readings)
        (turns_are [ (1000., -120.); (2000., 180.); (2200., 0.) ]))
    [ Turn.Dodge; Turn.Elsewhere ]

(* No picture for 400 ms as the run back ends, and it reads as held up. *)
let test_aside_after_a_run_back_even_if_held _ =
  assert_that
    (beside_a_wall
       (frames ~from_ms:0 ~to_ms:2600 still
       @ frames ~from_ms:3000 ~to_ms:3000 still
       @ frames ~from_ms:3200 ~to_ms:8000 running))
    (turns_are [ (1000., -120.); (2000., 180.); (3000., -120.); (5800., 0.) ])

(* On a line begun anew at 40 degrees. *)
let test_from_a_line_begun_anew _ =
  assert_that
    (held_between ~held_ms:held_in_two_turns_ms ~restarted:40. None (Some Wall))
    (turns_are always_left)

(* Between a fall side and a wall, the first turn takes a short 600 ms step
   away from the fall (bumping a wall is safe; a cliff is lethal). Only if
   still held up does it back straight up (750 ms) and take a short, shallow
   140 deg step toward the fall side, never lunging 120 deg off a ledge. *)
let test_no_long_turn_toward_an_edge _ =
  let away_then_shallow first second =
    [ (1000., first); (1600., 0.); (2600., 180.); (3400., second); (4000., 0.) ]
  in
  let alternating =
    [
      (1000., 180.);
      (1800., 140.);
      (2400., 0.);
      (3400., 180.);
      (4200., -140.);
      (4800., 0.);
    ]
  in
  List.iter
    (fun edge ->
      assert_that
        (held_between ~held_ms:2800 edge (Some Wall))
        (turns_are (away_then_shallow 120. (-140.)));
      assert_that
        (held_between ~held_ms:2800 (Some Wall) edge)
        (turns_are (away_then_shallow (-120.) 140.)))
    [ Some Sv_rules.Route_legs.Drop; Some River ];
  assert_that
    (held_between ~held_ms:held_in_two_turns_ms (Some Drop) (Some River))
    (turns_are alternating)

let test_away_from_a_fall_on_one_side _ =
  let held = held_between ~held_ms:held_in_two_turns_ms in
  assert_that (held (Some River) None) (turns_are always_right);
  assert_that (held (Some Drop) (Some Fence)) (turns_are always_right);
  assert_that (held None (Some Drop)) (turns_are always_left)

let () =
  run_test_tt_main
    ("Sv_avoid.Turn_from_wall"
    >::: [
           "turns_off_a_boulder" >:: test_turns_off_a_boulder;
           "runs_on_under_subtitles" >:: test_runs_on_under_subtitles;
           "no_turn_while_something_else_steers"
           >:: test_no_turn_while_something_else_steers;
           "held_through_a_dodge" >:: test_held_through_a_dodge;
           "one_side_still_in_a_dodge_is_no_wall"
           >:: test_one_side_still_in_a_dodge_is_no_wall;
           "a_dodge_ends_a_turn_and_is_held_up_anew"
           >:: test_a_dodge_ends_a_turn_and_is_held_up_anew;
           "a_still_scene_before_a_run_is_no_wall"
           >:: test_a_still_scene_before_a_run_is_no_wall;
           "a_still_menu_is_no_wall" >:: test_a_still_menu_is_no_wall;
           "the_dodge_ends_a_turn" >:: test_the_dodge_ends_a_turn;
           "a_turn_cut_short_was_one_too" >:: test_a_turn_cut_short_was_one_too;
           "a_later_dodge_does_not_move_its_end"
           >:: test_a_later_dodge_does_not_move_its_end;
           "after_a_turn_its_own_stick_has_a_second"
           >:: test_after_a_turn_its_own_stick_has_a_second;
           "loose_again_it_runs_on_as_before"
           >:: test_loose_again_it_runs_on_as_before;
           "still_held_it_tries_the_other_side_for_longer"
           >:: test_still_held_it_tries_the_other_side_for_longer;
           "another_wall_starts_over" >:: test_another_wall_starts_over;
           "another_wall_on_the_side_that_was_open"
           >:: test_another_wall_on_the_side_that_was_open;
           "another_wall_with_one_beside_the_way"
           >:: test_another_wall_with_one_beside_the_way;
           "how_long_a_wall_is_the_same" >:: test_how_long_a_wall_is_the_same;
           "no_turn_longer_than_three_first_ones"
           >:: test_no_turn_longer_than_three_first_ones;
           "away_from_a_fall_on_one_side" >:: test_away_from_a_fall_on_one_side;
           "never_toward_a_wall_on_one_side"
           >:: test_never_toward_a_wall_on_one_side;
           "straight_back_only_from_a_turn"
           >:: test_straight_back_only_from_a_turn;
           "nothing_after_a_run_back_cut_short"
           >:: test_nothing_after_a_run_back_cut_short;
           "aside_after_a_run_back_even_if_held"
           >:: test_aside_after_a_run_back_even_if_held;
           "from_a_line_begun_anew" >:: test_from_a_line_begun_anew;
           "no_long_turn_toward_an_edge" >:: test_no_long_turn_toward_an_edge;
         ])
