(* Turn_from_wall over Visual_stall. The recorded readings are the two ground
   bands' motion in the pictures of two of our own console walks; speeds are in
   pictures a second. The other readings are made up. *)
open OUnit2
open Matchers
module Stall = Sv_avoid.Visual_stall
module Turn = Sv_avoid.Turn_from_wall

(* A frame's time, the time since the one before it, and each band's speed and
   response. *)
type reading = float * float * (float * float) * (float * float)

(* Running until 49.7 s, then pressed on a boulder. *)
let onto_a_boulder : reading list =
  [
    (49050., 202., (0.0009, 0.58), (0.0020, 0.34));
    (49300., 244., (0.3092, 0.15), (0.0046, 0.34));
    (49500., 201., (0.3362, 0.14), (0.0040, 0.33));
    (49740., 242., (0.0012, 0.68), (0.0017, 0.46));
    (49940., 203., (0.0003, 0.63), (0.0003, 0.41));
    (50140., 203., (0.0011, 1.00), (0.0030, 1.00));
    (50350., 207., (0.0003, 1.00), (0.0008, 1.00));
    (50620., 267., (0.0003, 0.99), (0.0013, 1.00));
    (50820., 203., (0.0004, 0.87), (0.0003, 1.00));
    (51030., 205., (0.0002, 0.76), (0.0003, 1.00));
    (51280., 250., (0.0005, 0.85), (0.0000, 1.00));
  ]

(* Running over dark grass, a friend's subtitles over the left band. *)
let under_subtitles : reading list =
  [
    (121160., 202., (0.0049, 0.23), (0.0014, 0.39));
    (121420., 255., (0.0016, 0.40), (0.0015, 0.57));
    (121620., 205., (0.0005, 0.65), (0.0027, 0.53));
    (121840., 215., (0.0004, 0.82), (0.0019, 0.48));
    (122080., 240., (0.0008, 0.87), (0.0008, 0.53));
    (122280., 205., (0.0004, 0.93), (0.0009, 0.46));
    (122550., 263., (0.0008, 0.95), (0.0005, 0.53));
    (122750., 204., (0.0478, 0.16), (0.0023, 0.43));
  ]

let bands (left, right) : Stall.bands =
  let band (speed_per_s, response) = Some { Stall.speed_per_s; response } in
  { left = band left; right = band right }

(* Each frame's time and the turn after it. *)
let turns ?(steering = fun _ -> Turn.Own) readings =
  let frame (stall, turn, seen) (t_ms, _, left, right) =
    let stall, verdict = Stall.judge stall ~t_ms (bands (left, right)) in
    let turn = Turn.look turn ~restarted:0. ~t_ms (steering t_ms) verdict in
    let deg = Option.value (Turn.turned_deg turn ~restarted:0.) ~default:0. in
    (stall, turn, (t_ms, deg) :: seen)
  in
  let _, _, seen =
    List.fold_left frame (Stall.create (), Turn.start, []) readings
  in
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
    (fun i -> (float_of_int (from_ms + (i * 200)), 200., bands, bands))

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

let test_a_still_menu_is_no_wall _ =
  let steering t_ms = if t_ms < 5000. then Turn.Elsewhere else Turn.Own in
  let menu_then_run =
    frames ~from_ms:0 ~to_ms:5400 still
    @ frames ~from_ms:5600 ~to_ms:8000 running
  in
  assert_that (changes (turns ~steering menu_then_run)) is_empty

let test_the_dodge_ends_a_turn _ =
  let steering t_ms = if t_ms < 1500. then Turn.Own else Turn.Elsewhere in
  assert_that
    (changes (turns ~steering (frames ~from_ms:0 ~to_ms:2000 still)))
    (elements_are (List.map turn_at [ (1000., 120.); (1600., 0.) ]))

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

let () =
  run_test_tt_main
    ("Sv_avoid.Turn_from_wall"
    >::: [
           "turns_off_a_boulder" >:: test_turns_off_a_boulder;
           "runs_on_under_subtitles" >:: test_runs_on_under_subtitles;
           "no_turn_while_something_else_steers"
           >:: test_no_turn_while_something_else_steers;
           "a_still_menu_is_no_wall" >:: test_a_still_menu_is_no_wall;
           "the_dodge_ends_a_turn" >:: test_the_dodge_ends_a_turn;
           "loose_again_it_runs_on_as_before"
           >:: test_loose_again_it_runs_on_as_before;
           "still_held_it_tries_the_other_side_for_longer"
           >:: test_still_held_it_tries_the_other_side_for_longer;
           "another_wall_starts_over" >:: test_another_wall_starts_over;
           "how_long_a_wall_is_the_same" >:: test_how_long_a_wall_is_the_same;
           "no_turn_longer_than_three_first_ones"
           >:: test_no_turn_longer_than_three_first_ones;
         ])
