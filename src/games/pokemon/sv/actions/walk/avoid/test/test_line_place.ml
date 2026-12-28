(* Sv_avoid.Line_place: a walk's place on its line and the turn back to it. *)
open OUnit2
open Matchers
module Line_place = Sv_avoid.Line_place

let degrees = float_equal ~epsilon:0.01
let ran ?(on = Line_place.on_line) ms deg = Line_place.moved on ~dt_ms:ms ~deg

(* (name, how long it ran, turned by what, the turn then) *)
let turn_cases =
  [
    ("nothing held: straight on", 0., 0., 0.);
    ("right of its line: whole steps left", 1000., 30., -10.);
    ("left of its line: whole steps right", 1000., -30., 10.);
    ("a little off its line: still one step back", 1000., 6., -5.);
    ("on its line, nearly along it: the turn held", 100., 2., 2.);
    ("on its line, not along it: along it", 100., 4., 0.);
  ]

let turn_case (name, ms, deg, want) =
  name >:: fun _ -> assert_that (Line_place.turn (ran ms deg)) (degrees want)

let holds_the_last_turn _ =
  assert_that (Line_place.held Line_place.on_line) (degrees 0.);
  assert_that (Line_place.held (ran 100. 20.)) (degrees 20.)

(* The stick points right of a camera that looks 10 left of the line. *)
let now_where_an_estimate_has_it _ =
  let walk =
    Line_place.now_at (ran 1000. 20.) ~stick:(1., 0.)
      { x = 0.3; y = 2.; heading = -10. }
      ~deg:(-15.)
  in
  assert_that (Line_place.held walk) (degrees (-15.));
  assert_that (Line_place.off_line walk) (degrees 0.3);
  assert_that
    (Sv_motion.Walk_pose.at (Line_place.pose walk))
    (pair (degrees 2.) (degrees 0.3));
  assert_that (Sv_motion.Walk_pose.heading (Line_place.pose walk)) (degrees 80.)

(* A second to the right of an endless line, then against one 4 s long that
   starts and runs as it did: its place and the turn held stay. *)
let against_another_line _ =
  let walk = ran 1000. 90. in
  let shorter =
    Sv_motion.Walk_pose.path (Line_place.pose (Line_place.start ~length:4.))
  in
  let laid = Line_place.laid walk shorter in
  assert_that (Line_place.held laid) (degrees 90.);
  assert_that (Line_place.off_line laid) (degrees 1.);
  assert_that (Line_place.to_end_ms laid) (float_equal ~epsilon:1. 4123.)

let off_line_is_to_the_right _ =
  assert_that (Line_place.off_line (ran 1000. 30.)) (degrees 0.5);
  assert_that (Line_place.off_line (ran 1000. (-30.))) (degrees (-0.5))

(* Half a second along a line one second long, and 0.87 to its left: the end
   point is one second away, 60 degrees to the right. *)
let near_its_end = ran ~on:(Line_place.start ~length:1.) 1000. (-60.)

let the_end_point _ =
  assert_that (Line_place.to_end near_its_end) (degrees 60.);
  assert_that
    (Line_place.to_end_ms near_its_end)
    (float_equal ~epsilon:1. 1000.)

(* The end point is 62 degrees to the right here. *)
let to_end_is_in_whole_steps _ =
  let walk = ran ~on:(Line_place.start ~length:1.) 1000. (-56.) in
  assert_that (Line_place.to_end walk) (degrees 60.)

(* The camera turns this far right during the run: the line then lies as far to
   the left. *)
let ran_as_the_camera_turned camera_turn ms =
  Line_place.moved Line_place.on_line ~camera_turn ~dt_ms:ms ~deg:0.

(* One step back to the line, counted from the line's own heading. *)
let back_is_off_the_line's_heading _ =
  assert_that
    (Line_place.turn (ran_as_the_camera_turned 22. 1000.))
    (degrees (-27.))

let on_its_line_along_the_line's_heading _ =
  assert_that
    (Line_place.turn (ran_as_the_camera_turned 20. 100.))
    (degrees (-20.))

(* A second straight on, then three at 30 degrees to the right; the walk ran
   straight on for two. *)
let on_a_bent_line _ =
  let bent =
    Sv_motion.Recorded_path.of_points [ (0., 0.); (1., 0.); (3.6, 1.5) ]
  in
  let walk = ran ~on:(Line_place.on_path bent) 2000. 0. in
  assert_that (Line_place.off_line walk) (degrees (-0.5));
  assert_that (Line_place.turn walk) (degrees 45.)

(* 0.5 to the right of a line 3 long and 1 along it, the camera 90 to the right:
   the end lies 14 left of the line's heading. *)
let from_a_place_beside_the_line _ =
  let path = Sv_motion.Recorded_path.straight ~length:3. in
  let walk = Line_place.on_path ~from:{ x = 0.5; y = 1.; heading = 90. } path in
  assert_that (Line_place.off_line walk) (degrees 0.5);
  assert_that (Line_place.held walk) (degrees 0.);
  assert_that (Line_place.to_end_ms walk) (float_equal ~epsilon:1. 2062.);
  assert_that (Line_place.to_end walk) (degrees (-105.))

let the_end_point_is_behind_one_past_it _ =
  let walk = ran ~on:(Line_place.start ~length:1.) 1500. 0. in
  assert_that (Float.abs (Line_place.to_end walk)) (degrees 180.);
  assert_that (Line_place.to_end_ms walk) (float_equal ~epsilon:1. 500.)

let runs_where_the_stick_points _ =
  let walk =
    Line_place.moved Line_place.on_line ~stick:(1., 0.) ~dt_ms:1000. ~deg:0.
  in
  assert_that (Line_place.off_line walk) (degrees 1.)

let the_way_back_is_at_most_the_widest _ =
  assert_that (Line_place.to_line near_its_end) (degrees 45.);
  assert_that (Line_place.turn near_its_end) (degrees 45.)

(* With no end, the way to it is the way to the line. *)
let no_end_point _ =
  assert_that
    (Line_place.to_end_ms (ran 1000. 30.))
    (float_equal ~epsilon:1. 500.)

(* Seen one second ahead by a walk turned aside: the unturned stick still
   points along the line. *)
let on_the_plane _ =
  assert_that
    (Line_place.on_plane (ran 1000. 30.) { ahead = 1.; side = 0.5 })
    (pair (degrees 1.87) (degrees 1.))

let progress_cases =
  [
    ("straight on: all of it", 0., 1000.);
    ("turned by 60: half", 60., 500.);
    ("across: the least", 90., 400.);
    ("back: the least", 180., 400.);
  ]

let progress_case (name, deg, want) =
  name >:: fun _ ->
  assert_that
    (Line_place.progress ~deg ~ms:1000.)
    (float_equal ~epsilon:1. want)

(* (name, stick, where one 3 ahead and 1 to the right is along it) *)
let along_cases =
  [
    ("stick up: as the camera sees it", (0., 1.), (3., 1.));
    ("stick right: what was right is ahead", (1., 0.), (1., -3.));
    ("stick down: behind", (0., -1.), (-3., -1.));
  ]

let along_case (name, stick, (ahead, side)) =
  name >:: fun _ ->
  let seen = Line_place.along ~stick { ahead = 3.; side = 1. } in
  assert_that (seen.ahead, seen.side) (pair (degrees ahead) (degrees side))

let turned_cases =
  [
    ("no turn", 0., (0., 1.), (0., 1.));
    ("a quarter right", 90., (0., 1.), (1., 0.));
    ("a quarter left", -90., (0., 1.), (-1., 0.));
  ]

let turned_case (name, deg, stick, (x, y)) =
  name >:: fun _ ->
  assert_that (Line_place.turned deg stick) (pair (degrees x) (degrees y))

let () =
  run_test_tt_main
    ("line_place"
    >::: [
           "the turn" >::: List.map turn_case turn_cases;
           "the last turn is held" >:: holds_the_last_turn;
           "now where an estimate has it" >:: now_where_an_estimate_has_it;
           "against another line" >:: against_another_line;
           "off the line is to the right" >:: off_line_is_to_the_right;
           "the end point" >:: the_end_point;
           "to the end in whole steps" >:: to_end_is_in_whole_steps;
           "back is off the line's heading" >:: back_is_off_the_line's_heading;
           "on the line, along its heading"
           >:: on_its_line_along_the_line's_heading;
           "on a bent line" >:: on_a_bent_line;
           "from a place beside the line" >:: from_a_place_beside_the_line;
           "past the end point" >:: the_end_point_is_behind_one_past_it;
           "it runs where the stick points" >:: runs_where_the_stick_points;
           "no wider than the widest turn"
           >:: the_way_back_is_at_most_the_widest;
           "a line with no end" >:: no_end_point;
           "on the plane" >:: on_the_plane;
           "progress" >::: List.map progress_case progress_cases;
           "along the stick" >::: List.map along_case along_cases;
           "turned stick" >::: List.map turned_case turned_cases;
         ])
