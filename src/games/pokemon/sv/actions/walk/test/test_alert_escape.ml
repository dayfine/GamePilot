(* Sv_walk.Alert_escape: the turn a walk holds once a wild Pokémon's "!" shows,
   away from a mark near the way ahead and past one at the side. *)
open OUnit2
open Matchers
module Escape = Sv_walk.Alert_escape

(* A mark whose bar's centre is [x] pixels across the 1920-wide frame. *)
let mark_at ?(h = 60.) x : Sv_readers.Alert_mark.mark =
  { x = x -. 8.; y = 300.; w = 16.; h; solid = 0.8; ring = 0.8 }

let forward = (0., 1.)
let deg = equal_to ~printer:(Printf.sprintf "%.0f")

(* The frames at these times, each showing [marks], the stick forward. *)
let after ?(held = 0.) ?(off_line = 0.) ?(stick = forward) frames =
  List.fold_left
    (fun t (t_ms, marks) -> Escape.noticed t ~t_ms ~stick ~held ~off_line marks)
    Escape.calm frames

let turn ?(held = 0.) ?(want = 0.) t ~t_ms = Escape.turn t ~t_ms ~held ~want
let rounded x = Float.round x

let bearing_cases =
  [
    ("the middle", 960., 0.);
    ("the right edge", 1920., 34.);
    ("left", 460., -20.);
  ]

let bearing_case (name, x, want) =
  name >:: fun _ ->
  assert_that (rounded (Escape.bearing (mark_at x))) (deg want)

let calm_keeps_the_turn _ =
  assert_that (turn Escape.calm ~t_ms:0. ~want:20.) (deg 20.)

let one_frame_is_not_a_mark _ =
  let t = after [ (0., [ mark_at 1000. ]) ] in
  assert_that (turn t ~t_ms:16. ~want:10.) (deg 10.);
  assert_bool "not fleeing" (not (Escape.fleeing t ~t_ms:16.))

(* As two looks in a row can be, the pictures between them not read. *)
let two_frames_a_look_apart_are_a_mark _ =
  let t = after [ (0., [ mark_at 1000. ]); (180., [ mark_at 1000. ]) ] in
  assert_that
    (Escape.fleeing t ~t_ms:180.)
    (equal_to ~printer:string_of_bool true)

let two_frames_far_apart_are_not_a_mark _ =
  let t = after [ (0., [ mark_at 1000. ]); (400., [ mark_at 1000. ]) ] in
  assert_that (turn t ~t_ms:416. ~want:10.) (deg 10.)

(* A mark 10 degrees right of the way ahead: left until it is 24 off. *)
let ahead_on_the_right_turns_left _ =
  let x = 960. +. (1400. *. tan (10. *. Float.pi /. 180.)) in
  let t = after [ (0., [ mark_at x ]); (16., [ mark_at x ]) ] in
  assert_bool "fleeing" (Escape.fleeing t ~t_ms:16.);
  assert_that (rounded (turn t ~t_ms:16. ~want:20.)) (deg (-14.))

let ahead_on_the_left_turns_right _ =
  let x = 960. -. (1400. *. tan (10. *. Float.pi /. 180.)) in
  let t = after [ (0., [ mark_at x ]); (16., [ mark_at x ]) ] in
  assert_that (rounded (turn t ~t_ms:16.)) (deg 14.)

let dead_ahead_turns_to_the_line's_side _ =
  let frames = [ (0., [ mark_at 960. ]); (16., [ mark_at 960. ]) ] in
  assert_that
    (rounded (turn (after ~off_line:1.5 frames) ~t_ms:16.))
    (deg (-24.));
  assert_that
    (rounded (turn (after ~off_line:(-1.5) frames) ~t_ms:16.))
    (deg 24.)

(* The way ahead is where the turned stick points: a mark in the middle of the
   view is 20 degrees left of a walk already turned 20 right. *)
let judged_from_the_turned_stick _ =
  let frames = [ (0., [ mark_at 960. ]); (16., [ mark_at 960. ]) ] in
  let t = after ~held:20. frames in
  assert_that (rounded (turn t ~t_ms:16. ~held:20.)) (deg 24.)

(* A mark at the frame's right edge (34 deg) is already past 24 deg clearance:
   run past without turning. *)
let at_the_frame's_edge_is_run_past _ =
  let frames = [ (0., [ mark_at 1912. ]); (16., [ mark_at 1912. ]) ] in
  let t = after frames in
  assert_that
    (Escape.fleeing t ~t_ms:16.)
    (equal_to ~printer:string_of_bool false);
  assert_that (rounded (turn t ~t_ms:16.)) (deg 0.)

(* A mark >= 18 deg off that is diverging outward between frames is already
   being passed cleanly (e.g. Girafarig at -19 -> -22 deg): run past. *)
let diverging_side_mark_is_run_past _ =
  let x1 = 960. -. (1400. *. tan (19. *. Float.pi /. 180.)) in
  let x2 = 960. -. (1400. *. tan (22. *. Float.pi /. 180.)) in
  let t = after [ (0., [ mark_at x1 ]); (16., [ mark_at x2 ]) ] in
  assert_that
    (Escape.fleeing t ~t_ms:16.)
    (equal_to ~printer:string_of_bool false);
  assert_that (rounded (turn t ~t_ms:16.)) (deg 0.)

(* A walk already turned 40 left of a mark 30 right of the view: the mark is 70
   off its way, run past, and no turn back toward it. *)
let well_to_the_side_is_run_past _ =
  let x = 960. +. (1400. *. tan (30. *. Float.pi /. 180.)) in
  let frames = [ (0., [ mark_at x ]); (16., [ mark_at x ]) ] in
  let t = after ~held:(-40.) frames in
  assert_that
    (Escape.fleeing t ~t_ms:16.)
    (equal_to ~printer:string_of_bool false);
  assert_that (turn t ~t_ms:16. ~held:(-40.) ~want:(-50.)) (deg (-50.));
  assert_that (turn t ~t_ms:16. ~held:(-40.) ~want:0.) (deg (-40.))

(* A mark long gone leaves nothing behind: a new one is judged afresh. *)
let an_old_escape_is_forgotten _ =
  let later = 5000. in
  let far_x = 960. +. (1400. *. tan (14. *. Float.pi /. 180.)) in
  let t =
    after
      [
        (0., [ mark_at 1100. ]);
        (16., [ mark_at 1100. ]);
        (33., []);
        (later, [ mark_at far_x ]);
        (later +. 16., [ mark_at far_x ]);
      ]
  in
  assert_that (rounded (turn t ~t_ms:(later +. 16.))) (deg (-10.))

let held_after_the_mark_goes _ =
  let x = 1100. in
  let t = after [ (0., [ mark_at x ]); (16., [ mark_at x ]); (33., []) ] in
  let fled = turn t ~t_ms:33. in
  assert_bool "turned left" (fled < -15.);
  assert_that (turn t ~t_ms:600.) (deg fled);
  assert_that (turn t ~t_ms:(16. +. Escape.hold_ms +. 1.) ~want:20.) (deg 20.);
  assert_bool "over"
    (not (Escape.fleeing t ~t_ms:(16. +. Escape.hold_ms +. 1.)))

(* Once turned away the mark is at the side: the turn is kept, not redone. *)
let the_turn_is_kept_while_the_mark_shows _ =
  let x = 1100. in
  let t = after [ (0., [ mark_at x ]); (16., [ mark_at x ]) ] in
  let fled = turn t ~t_ms:16. in
  let t =
    List.fold_left
      (fun t t_ms ->
        Escape.noticed t ~t_ms ~stick:forward ~held:fled ~off_line:0.
          [ mark_at x ])
      t [ 33.; 50.; 66. ]
  in
  assert_that (turn t ~t_ms:66. ~held:fled) (deg fled);
  assert_bool "still fleeing" (Escape.fleeing t ~t_ms:(66. +. Escape.hold_ms))

(* The reader gives the tallest mark first. *)
let the_first_mark_counts _ =
  let near = mark_at ~h:120. 700. and far = mark_at ~h:40. 1000. in
  let t = after [ (0., [ near; far ]); (16., [ near; far ]) ] in
  assert_bool "turned right, from the near one" (turn t ~t_ms:16. > 0.)

(* A turn given outright is held as one from a mark, and as long. *)
let a_given_turn_is_held _ =
  let t = Escape.turned Escape.calm ~t_ms:100. ~deg:40. in
  assert_bool "fleeing" (Escape.fleeing t ~t_ms:100.);
  assert_that (turn t ~t_ms:600. ~want:(-20.)) (deg 40.);
  assert_that (turn t ~t_ms:(101. +. Escape.hold_ms) ~want:(-20.)) (deg (-20.))

let standing_still_heads_nowhere _ =
  let frames = [ (0., [ mark_at 1000. ]); (16., [ mark_at 1000. ]) ] in
  let t = after ~stick:(0., 0.) frames in
  assert_that (turn t ~t_ms:16. ~want:10.) (deg 10.)

let capped _ =
  let frames = [ (0., [ mark_at 400. ]); (16., [ mark_at 400. ]) ] in
  let t = after ~stick:(-0.5, 0.87) frames in
  assert_bool "at most 45" (Float.abs (turn t ~t_ms:16.) <= 45.)

let suite =
  "Sv_walk.Alert_escape"
  >::: List.map bearing_case bearing_cases
       @ [
           "calm keeps the walk's own turn" >:: calm_keeps_the_turn;
           "one frame is not a mark" >:: one_frame_is_not_a_mark;
           "two frames a look apart are a mark"
           >:: two_frames_a_look_apart_are_a_mark;
           "two frames far apart are not a mark"
           >:: two_frames_far_apart_are_not_a_mark;
           "ahead on the right: left" >:: ahead_on_the_right_turns_left;
           "ahead on the left: right" >:: ahead_on_the_left_turns_right;
           "dead ahead: to the line's side"
           >:: dead_ahead_turns_to_the_line's_side;
           "judged from the turned stick" >:: judged_from_the_turned_stick;
           "at the frame's edge: run past" >:: at_the_frame's_edge_is_run_past;
           "diverging side mark: run past" >:: diverging_side_mark_is_run_past;
           "well to the side: run past" >:: well_to_the_side_is_run_past;
           "an old escape is forgotten" >:: an_old_escape_is_forgotten;
           "held after the mark goes" >:: held_after_the_mark_goes;
           "the turn is kept while the mark shows"
           >:: the_turn_is_kept_while_the_mark_shows;
           "the first mark counts" >:: the_first_mark_counts;
           "a given turn is held as long" >:: a_given_turn_is_held;
           "standing still heads nowhere" >:: standing_still_heads_nowhere;
           "capped" >:: capped;
         ]

let () = run_test_tt_main suite
