(* A path becomes sticks (Sv_ways.Path_sticks). *)
open OUnit2
open Matchers
module Path = Sv_ways.Planned_path
module Sticks = Sv_ways.Path_sticks
module Motion = Sv_motion.Motion
module Line = Sv_motion.Recorded_path
module Args = Sv_rules.Walk_args
module Route = Sv_rules.Goal_route

let place x y : Route.point = { x; y }
let before = (0., 1.)

let path ?(heading = 0.) ?(ending = Path.Last_point) camera points : Path.t =
  { from = { x = 0.; y = 0.; heading }; points; camera; ending }

let lay ?(motion = Motion.on_foot) ?(camera = Sticks.As_it_is) =
  Sticks.lay motion ~before ~camera

let near = float_equal ~epsilon:0.15

(* A line's axes are the other way round. *)
let ends_at x y =
  field
    (fun (laid : Sticks.laid) -> Line.end_point laid.line)
    (pair (near y) (near x))

let pushes (laid : Sticks.laid) =
  List.map
    (fun (m : Args.stick_move) -> (fst m.right_stick, m.hold_ms))
    laid.moves

let lefts (laid : Sticks.laid) =
  List.map (fun (m : Args.stick_move) -> (m.x, m.y)) laid.moves

let test_straight _ =
  let laid = lay (path Turns [ place 0. 4. ]) in
  assert_that (pushes laid) (elements_are [ equal_to (0., 4_000) ]);
  assert_that laid (ends_at 0. 4.);
  assert_that laid.ends_facing (float_equal 0.)

let test_a_bend_is_run_round _ =
  let laid = lay (path Turns [ place 0. 4.; place 6. 4. ]) in
  assert_that laid (ends_at 6. 4.);
  assert_that laid.ends_facing (gt (module Float_ord) 90.);
  let furthest_right =
    List.init 100 (fun n -> Line.point_at laid.line (0.1 *. float_of_int n))
    |> List.fold_left (fun most (_, right) -> Float.max most right) 0.
  in
  assert_that furthest_right (ge (module Float_ord) 4.);
  (* The curve swings wide of the corner. *)
  let furthest =
    List.init 100 (fun n -> Line.point_at laid.line (0.1 *. float_of_int n))
    |> List.fold_left (fun most (ahead, _) -> Float.max most ahead) 0.
  in
  assert_that furthest (gt (module Float_ord) 5.)

(* Aside of the camera, which looks to the right. *)
let test_the_camera_stays _ =
  let laid = lay (path ~heading:90. Stays [ place 0. 3. ]) in
  assert_that (lefts laid)
    (elements_are [ pair (float_equal (-1.)) (float_equal 0.) ]);
  assert_that laid.ends_facing (float_equal 90.)

let test_the_camera_follows _ =
  let laid = lay (path Follows [ place 1.5 0.5 ]) in
  assert_that laid
    (field
       (fun (laid : Sticks.laid) -> Line.end_point laid.line)
       (pair (float_equal ~epsilon:0.4 0.5) (float_equal ~epsilon:0.4 1.5)));
  assert_that laid.ends_facing (gt (module Float_ord) 30.)

(* From looking right of behind, on to the right: past 180 degrees. *)
let test_the_heading_is_wrapped _ =
  let laid = lay (path ~heading:170. Turns [ place (-2.) (-8.) ]) in
  assert_that laid.ends_facing (lt (module Float_ord) (-160.))

let test_nowhere_to_run _ =
  let no_moves = field (fun (laid : Sticks.laid) -> laid.moves) is_empty in
  assert_that (lay (path Turns [ place 1. 0. ])) no_moves;
  assert_that (lay (path ~heading:90. Turns [ place 0. 0. ])) no_moves;
  assert_that (lay (path Stays [ place 0. 0. ])) no_moves;
  assert_that (lay (path Follows [ place 0. 0.2 ])) no_moves;
  assert_that (lay (path ~ending:(After_ms 0) Turns [ place 0. 4. ])) no_moves;
  assert_that
    (lefts (lay (path Stays [ place 0. 2.; place 0. 2.; place 2. 2. ])))
    (elements_are [ equal_to (0., 1.); equal_to (1., 0.) ])

let test_it_ends_in_time _ =
  let ending = Path.After_ms 1_500 in
  let laid = lay (path ~ending Turns [ place 0. 4. ]) in
  assert_that (pushes laid) (elements_are [ equal_to (0., 1_500) ])

(* Gently, after the turn: the line is the same. *)
let test_a_camera_wish _ =
  let bend = path Turns [ place 5. 30. ] in
  let wish = Sticks.Tilt { by = -3.2725; from = 24. } in
  let level = lay bend and tilted = lay ~camera:wish bend in
  let turn_ms = snd (List.hd (pushes level))
  and all_ms = Sv_motion.Stick_moves.total_ms level.moves in
  assert_that
    (List.map
       (fun (m : Args.stick_move) -> (m.right_stick, m.hold_ms))
       tilted.moves)
    (elements_are
       [
         equal_to ((0.35, 0.), turn_ms);
         equal_to ((0., 0.35), 100);
         equal_to ((0., 0.), all_ms - turn_ms - 100);
       ]);
  assert_that
    (Line.end_point tilted.line)
    (equal_to (Line.end_point level.line));
  assert_that tilted.ends_facing (float_equal level.ends_facing);
  let laid_into wish = Sticks.tilted Motion.on_foot wish level.moves in
  assert_that (laid_into wish) (equal_to tilted.moves);
  assert_that (laid_into As_it_is) (equal_to level.moves)

(* Run from where the player is, the way the camera looks. *)
let test_sticks_of_no_path _ =
  let ahead : Args.stick_move =
    {
      x = 0.;
      y = 1.;
      right_stick = (0., 0.);
      hold_ms = 2_000;
      jump = false;
      dash = false;
    }
  in
  let laid =
    Sticks.of_sticks Motion.on_foot ~before ~camera:As_it_is
      ~from:{ x = 1.; y = 3.; heading = 90. }
      [ ahead ]
  in
  assert_that laid.moves (elements_are [ equal_to ahead ]);
  assert_that laid (ends_at 3. 3.);
  assert_that laid.ends_facing (float_equal 90.)

(* Half a push runs at full pace on foot, at half of it by the push. *)
let test_each_way_to_travel _ =
  let half : Args.stick_move =
    {
      x = 0.;
      y = 0.5;
      right_stick = (0., 0.);
      hold_ms = 2_000;
      jump = false;
      dash = false;
    }
  in
  let run motion =
    Sticks.of_sticks motion ~before ~camera:As_it_is
      ~from:{ x = 0.; y = 0.; heading = 0. }
      [ half ]
  in
  assert_that (run Motion.on_foot) (ends_at 0. 2.);
  assert_that (run Motion.on_foot_by_push) (ends_at 0. 1.);
  (* From a stand the player on foot sets off 100 ms late. *)
  let last motion =
    Sticks.runs motion ~before:(0., 0.) (path Stays [ place 0. 3. ])
    |> Option.map (fun (run : Path.run) ->
           (List.nth run.places (List.length run.places - 1)).y)
  in
  let far y = is_some_and (float_equal ~epsilon:0.01 y) in
  assert_that (last Motion.on_foot) (far 2.9);
  assert_that (last Motion.on_foot_by_push) (far 3.)

(* What a planner is told is what is laid. *)
let test_it_tells_a_planner_how_it_runs _ =
  let runs = Sticks.runs Motion.on_foot ~before in
  let last (run : Path.run) = List.nth run.places (List.length run.places - 1)
  and there = path Turns [ place 0. 4. ] in
  assert_that (runs there)
    (is_some_and
       (all_of
          [
            field (fun (run : Path.run) -> run.lasts_ms) (equal_to 4_000);
            field
              (fun run -> Route.distance (last run) (place 0. 4.))
              (lt (module Float_ord) 0.15);
          ]));
  assert_that (runs (path Turns [ place 1. 0. ])) is_none

let () =
  run_test_tt_main
    ("path sticks"
    >::: [
           "straight" >:: test_straight;
           "a bend" >:: test_a_bend_is_run_round;
           "the camera stays" >:: test_the_camera_stays;
           "the camera follows" >:: test_the_camera_follows;
           "the heading wrapped" >:: test_the_heading_is_wrapped;
           "nowhere to run" >:: test_nowhere_to_run;
           "an end in time" >:: test_it_ends_in_time;
           "a camera wish" >:: test_a_camera_wish;
           "sticks of no path" >:: test_sticks_of_no_path;
           "each way to travel" >:: test_each_way_to_travel;
           "for a planner" >:: test_it_tells_a_planner_how_it_runs;
         ])
