(* Sv_dodging.Known_on_plane: what a walk has seen, brought on by the time and by
   the estimate's corrections of the player. *)
open OUnit2
open Matchers
open Made_up_walk
module Known = Sv_dodging.Known_on_plane
module Line = Sv_avoid.Line_place
module Planned = Sv_avoid.Planned_dodge
module Pose = Sv_motion.Walk_pose

let near v = float_equal ~epsilon:0.02 v

(* It has run ahead from the origin since 0, and got going in 0.1 s. *)
let running = sent ~from_ms:0. [ ahead 60_000 ] standing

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
  let walk = known.walk in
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
  (* Looked at for 400 ms with the player kept at 2 s, for plain numbers. *)
  let look plan t_ms =
    Planned.seen plan ~ground ~walk ~t_ms ~stick:(0., 1.) ~held:0. things
  in
  let later plan = Planned.moved plan ~walk ~dt_ms:200. in
  let plan =
    look (later (look (later (look known.plan 2_000.)) 2_200.)) 2_400.
  in
  Known.with_plan known plan

(* How far ahead and to the side the Pokémon are. *)
let believed (known : Known.t) =
  List.map
    (fun (p : Sv_avoid.Overworld_camera.pokemon) -> (p.ahead, p.side))
    (Planned.believed known.plan ~walk:known.walk)

let there (ahead, side) = pair (near ahead) (near side)

(* {1 Brought on with nothing corrected} *)

let the_player_nears_what_was_seen _ =
  let known = on running ~to_ms:2_500. (after_two_seconds ()) in
  assert_that (believed known) (elements_are [ there (1.5, -0.5) ]);
  assert_that known.at_ms (near 2_500.)

let the_stick_and_its_turn _ =
  let known =
    Known.moved_on running (after_two_seconds ()) ~to_ms:2_000. ~stick:(1., 0.)
      ~deg:15.
  in
  assert_that (Line.held known.walk) (near 15.);
  assert_that (Pose.heading (Line.pose known.walk)) (near 90.)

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
  assert_that (Pose.at (Line.pose known.walk)) (pair (near 1.9) (near 0.));
  assert_that (Line.off_line known.walk) (near (-1.316));
  assert_that (Pose.restarted (Line.pose known.walk)) (near 20.)

(* A picture may be older than what is known. *)
let never_back_in_time _ =
  let known = on running ~to_ms:1_000. (after_two_seconds ()) in
  assert_that known.at_ms (near 2_000.);
  assert_that (Pose.at (Line.pose known.walk)) (pair (near 1.9) (near 0.));
  assert_that (believed (on running ~to_ms:2_700. known)) (size_is 1);
  assert_that (believed (on running ~to_ms:3_000. known)) is_empty

(* In view, one no picture shows for a second is not there. *)
let forgotten_unless_out_of_view _ =
  let believed_after ms ~side =
    believed (on running ~to_ms:(2_000. +. ms) (after_two_seconds ~side ()))
  in
  assert_that (believed_after 700. ~side:(-0.5)) (size_is 1);
  assert_that (believed_after 1_000. ~side:(-0.5)) is_empty;
  assert_that (believed_after 1_400. ~side:(-1.1)) (size_is 1)

(* The new line runs beside the player, 0.5 to the right. *)
let a_new_line_leaves_the_rest _ =
  let known = after_two_seconds () in
  let beside = Sv_motion.Recorded_path.of_points [ (0., 0.5); (20., 0.5) ] in
  let anew =
    Known.with_walk known (Line.onto known.walk ~stick:(0., 1.) beside)
  in
  assert_that (Line.off_line anew.walk) (near (-0.5));
  assert_that anew.at_ms (near 2_000.);
  assert_that
    (believed (on running ~to_ms:2_000. anew))
    (elements_are (List.map there (believed known)))

(* The stick points right: what was ahead is to its left. *)
let a_stick_aside_moves_no_pokemon _ =
  let aside known =
    Known.moved_on running known ~to_ms:2_000. ~stick:(1., 0.) ~deg:0.
  in
  assert_that
    (believed (aside (aside (after_two_seconds ()))))
    (elements_are [ there (-0.5, -2.) ])

let its_dodge_has_the_delays_given _ =
  let slow =
    {
      Sv_motion.Loop_delays.on_console with
      picture_lag_ms = 900.;
      swap_ms = 700;
    }
  in
  let known = Known.start slow (Line.start ~length:20.) ~ground:[] ~at_ms:0. in
  assert_that
    (known.plan = Planned.start slow)
    (equal_to ~printer:string_of_bool true)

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
    (elements_are (List.map there (believed known)));
  assert_that (Pose.at (Line.pose known_after.walk)) (pair (near 2.) (near 0.3));
  assert_that (Line.off_line known.walk) (near 0.)

(* The error is that of the time before, not of the run since. *)
let corrected_before_it_runs_on _ =
  let known = on (corrected ()) ~to_ms:2_500. (after_two_seconds ()) in
  assert_that (believed known) (elements_are [ there (1.5, -0.5) ])

(* The route is where it was, the player beside it, and so is the rock. *)
let the_line_and_known_ground_stay _ =
  let known = on (corrected ()) ~to_ms:2_000. (after_two_seconds ()) in
  assert_that (Line.off_line known.walk) (near 0.3);
  assert_that known.ground (elements_are [ pair (near 3.) (near 0.5) ])

(* {1 A hold told late} *)

(* The player has stood since 1.5 s: the Pokémon is still 2 ahead of them. *)
let a_hold_moves_it_too _ =
  let held = Estimate.held running ~from_ms:1_500. ~to_ms:2_400. in
  let known = on held ~to_ms:2_400. (after_two_seconds ()) in
  assert_that (believed known)
    (elements_are (List.map there (believed (after_two_seconds ()))));
  assert_that (Pose.at (Line.pose known.walk)) (pair (near 1.5) (near 0.))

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
           "a new line leaves the rest" >:: a_new_line_leaves_the_rest;
           "a stick aside moves no Pokémon" >:: a_stick_aside_moves_no_pokemon;
           "its dodge has the delays given" >:: its_dodge_has_the_delays_given;
           "corrected before it runs on" >:: corrected_before_it_runs_on;
           "what was seen moves with the player"
           >:: what_was_seen_moves_with_the_player;
           "the line and known ground stay" >:: the_line_and_known_ground_stay;
           "a hold moves it too" >:: a_hold_moves_it_too;
         ])
