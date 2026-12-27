(* Sv_dodging.Known_on_plane: what the estimate's corrections do to what a walk has
   seen from where it thought the player was. *)
open OUnit2
open Matchers
module Known = Sv_dodging.Known_on_plane
module Line = Sv_avoid.Line_place
module Planned = Sv_avoid.Planned_dodge
module Estimate = Sv_place.Walk_estimate
module Pose = Sv_motion.Walk_pose

type seen = Sv_avoid.Overworld_camera.pokemon = { ahead : float; side : float }
[@@deriving test_matcher, show]

let near v = float_equal ~epsilon:0.02 v

let run_on : Sv_rules.Walk_args.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (0., 0.);
    hold_ms = 60_000;
    jump = false;
    dash = false;
  }

let running =
  let start : Sv_motion.Goal_walk.pose = { x = 0.; y = 0.; heading = 0. } in
  let tilt = Estimate.usual_tilt in
  Estimate.sent
    (Estimate.start Sv_motion.Loop_delays.on_console
       Sv_motion.Motion.on_foot_by_push ~tilt start)
    { asked_ms = 0.; from_ms = 0.; moves = [ run_on ] }

let on estimate ~to_ms known =
  Known.moved_on estimate known ~to_ms ~stick:(0., 1.) ~deg:0.

(* A Pokémon seen after two seconds, 2 s ahead, and ground known before. *)
let rock = (3., 0.5)

let after_two_seconds ?(side = -0.5) () =
  let line = Line.start ~length:20. in
  let known =
    on running ~to_ms:2_000.
      (Known.start Sv_motion.Loop_delays.on_console line ~ground:[ rock ]
         ~at_ms:0.)
  in
  let walk = known.gap in
  let ground : Planned.ground =
    { room = Sv_avoid.Free_way.not_measured; rocks = []; known = known.ground }
  in
  let things : Sv_avoid.Things_seen.t =
    {
      pokemon = [ { ahead = 2.; side } ];
      certain = [];
      doubtful = [];
      alert = None;
      sides = None;
    }
  in
  let look plan t_ms =
    Planned.seen plan ~ground ~walk ~t_ms ~stick:(0., 1.) ~held:0. things
  in
  let later plan = Planned.moved plan ~walk ~dt_ms:200. in
  let plan =
    look (later (look (later (look known.plan 2_000.)) 2_200.)) 2_400.
  in
  Known.with_plan known plan

let believed (known : Known.t) = Planned.believed known.plan ~walk:known.gap
let same_place (p : seen) = match_seen ~ahead:(near p.ahead) ~side:(near p.side)

(* {1 Brought on with nothing corrected} *)

let the_player_nears_what_was_seen _ =
  let known = on running ~to_ms:2_500. (after_two_seconds ()) in
  assert_that (believed known)
    (elements_are [ same_place { ahead = 1.5; side = -0.5 } ]);
  assert_that known.at_ms (near 2_500.)

let the_stick_and_its_turn _ =
  let known =
    Known.moved_on running (after_two_seconds ()) ~to_ms:2_000. ~stick:(1., 0.)
      ~deg:15.
  in
  assert_that (Line.held known.gap) (near 15.);
  assert_that (Pose.heading (Line.pose known.gap)) (near 90.)

let starts_at_its_time _ =
  let line = Line.start ~length:20. in
  let known =
    Known.start Sv_motion.Loop_delays.on_console line ~ground:[ rock ]
      ~at_ms:700.
  in
  assert_that known.at_ms (near 700.);
  assert_that (on running ~to_ms:300. known).at_ms (near 700.)

(* A line slanted by 30 degrees, from (1, 1), and a stick that a new stretch has
   turned by 20: the player beside the line, and the turn told, are kept. *)
let its_line_and_stretches_stay _ =
  let line = Sv_motion.Recorded_path.of_points [ (1., 1.); (9.66, 6.) ] in
  let stick = Line.turned 20. (0., 1.) in
  let walk = Line.onto (Line.on_path line) ~stick line in
  let known =
    Known.start Sv_motion.Loop_delays.on_console walk ~ground:[] ~at_ms:0.
  in
  let known = Known.moved_on running known ~to_ms:2_000. ~stick ~deg:0. in
  assert_that (Pose.at (Line.pose known.gap)) (pair (near 2.) (near 0.));
  assert_that (Line.off_line known.gap) (near (-1.366));
  assert_that (Pose.restarted (Line.pose known.gap)) (near 20.)

(* A picture may be older than what is known. *)
let never_back_in_time _ =
  let known = on running ~to_ms:1_000. (after_two_seconds ()) in
  assert_that known.at_ms (near 2_000.);
  assert_that (Pose.at (Line.pose known.gap)) (pair (near 2.) (near 0.))

(* In view, one no picture shows for a second is not there. *)
let forgotten_unless_out_of_view _ =
  let believed_after ms ~side =
    believed (on running ~to_ms:(2_000. +. ms) (after_two_seconds ~side ()))
  in
  assert_that (believed_after 700. ~side:(-0.5)) (size_is 1);
  assert_that (believed_after 1_000. ~side:(-0.5)) is_empty;
  assert_that (believed_after 1_400. ~side:(-1.1)) (size_is 1)

let on_a_line_laid_anew _ =
  let known = after_two_seconds () in
  let beside = Line.moved known.gap ~dt_ms:1_000. ~deg:30. in
  let anew = Known.with_gap known beside in
  assert_that (Line.off_line anew.gap) (near 0.5);
  assert_that anew.at_ms (near 2_000.)

(* {1 A place read in a picture} *)

(* The picture of 2 s had the player 0.3 to the right, looking 5 degrees off. *)
let corrected () =
  let place : Sv_motion.Goal_walk.pose = { x = 0.3; y = 2.; heading = 5. } in
  let estimate, believed =
    Estimate.look running { taken_ms = 2_000.; read_ms = 2_000.; place }
  in
  assert_that believed (is_some_and __);
  estimate

let what_was_seen_moves_with_the_player _ =
  let known = after_two_seconds () in
  let known_after = on (corrected ()) ~to_ms:2_000. known in
  assert_that (believed known) (size_is 1);
  assert_that (believed known_after)
    (elements_are (List.map same_place (believed known)));
  assert_that (Pose.at (Line.pose known_after.gap)) (pair (near 2.) (near 0.3));
  assert_that (Line.off_line known.gap) (near 0.)

(* The error is that of the time before, not of the run since. *)
let corrected_before_it_runs_on _ =
  let known = on (corrected ()) ~to_ms:2_500. (after_two_seconds ()) in
  assert_that (believed known)
    (elements_are [ same_place { ahead = 1.5; side = -0.5 } ])

(* The route is where it was, the player beside it, and so is the rock. *)
let the_line_and_known_ground_stay _ =
  let known = on (corrected ()) ~to_ms:2_000. (after_two_seconds ()) in
  assert_that (Line.off_line known.gap) (near 0.3);
  assert_that known.ground (elements_are [ pair (near 3.) (near 0.5) ])

(* {1 A hold told late} *)

(* The player has stood since 1.5 s: the Pokémon is still 2 ahead of them. *)
let a_hold_moves_it_too _ =
  let held = Estimate.held running ~from_ms:1_500. ~to_ms:2_400. in
  let known = on held ~to_ms:2_400. (after_two_seconds ()) in
  assert_that (believed known)
    (elements_are (List.map same_place (believed (after_two_seconds ()))));
  assert_that (Pose.at (Line.pose known.gap)) (pair (near 1.5) (near 0.))

let () =
  run_test_tt_main
    ("known on the plane"
    >::: [
           "the player nears what was seen" >:: the_player_nears_what_was_seen;
           "the stick and its turn" >:: the_stick_and_its_turn;
           "starts at its time" >:: starts_at_its_time;
           "its line and stretches stay" >:: its_line_and_stretches_stay;
           "never back in time" >:: never_back_in_time;
           "forgotten unless out of view" >:: forgotten_unless_out_of_view;
           "on a line laid anew" >:: on_a_line_laid_anew;
           "corrected before it runs on" >:: corrected_before_it_runs_on;
           "what was seen moves with the player"
           >:: what_was_seen_moves_with_the_player;
           "the line and known ground stay" >:: the_line_and_known_ground_stay;
           "a hold moves it too" >:: a_hold_moves_it_too;
         ])
