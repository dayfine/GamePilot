(* Where a stretch of the way begins once the walker takes it
   (Sv_dodging.Way_taken): it was worked out for another place. *)
open OUnit2
open Matchers
open Made_up_walk
module Taken = Sv_dodging.Way_taken
module Source = Sv_dodging.Way_source
module Path = Sv_ways.Planned_path
module Line = Sv_motion.Recorded_path
module Args = Sv_rules.Walk_args
module Route = Sv_rules.Goal_route

let place x y : Route.point = { x; y }
let move ?(x = 0.) hold_ms : Args.stick_move = { (ahead hold_ms) with x }

(* It has run ahead from the origin since 0. *)
let estimate = sent ~from_ms:0. [ move 9_000 ] standing

let path ?(x = 0.) ?(y = 0.) points : Path.t =
  { from = { x; y; heading = 0. }; points; camera = Turns; ending = Last_point }

let on_the_run ?(camera = Sv_ways.Path_sticks.As_it_is) ?(estimate = estimate)
    ?(turned = 0.) stretch =
  let worked_out : Source.worked_out =
    { asked_ms = 3_000.; start_ms = 3_500. }
  in
  Taken.on_the_run estimate ~at_ms:4_000. ~starts_ms:4_160. ~turned ~camera
    { stretch; worked_out }

let taken stretch = snd (on_the_run stretch)
let line f = field (fun (laid : Sv_ways.Path_sticks.laid) -> f laid.line)
let is want = equal_to ~printer:string_of_bool want
let near = float_equal ~epsilon:0.15
let starts_at x y = line (fun l -> Line.point_at l 0.) (pair (near y) (near x))
let ends_at x y = line Line.end_point (pair (near y) (near x))

(* By then the player has run about 4 s, not the 3.4 it was worked out for. *)
let test_from_where_the_player_is _ =
  assert_that
    (taken (Path (path ~y:3.4 [ place 0. 3.5; place 3. 12. ])))
    (all_of [ starts_at 0. 4.06; ends_at 3. 12. ])

(* Beside the player, inside the circle of its turn: no sticks run there. *)
let test_a_point_come_too_near _ =
  let near_by = path ~x:(-4.) ~y:0. [ place 0.8 4.4 ] in
  let laid = taken (Path near_by) in
  assert_that laid (starts_at (-4.) 0.);
  assert_that laid.moves (not_ is_empty)

(* Planned from straight below its first point, with no turn up to there; from
   where the player is by then it turns the camera this much. *)
let test_how_much_more_it_may_turn _ =
  let starts_across points =
    let x = (List.hd points : Route.point).x in
    snd (Line.point_at (taken (Path (path ~x points))).line 0.)
  in
  let from_the_player = near 0. in
  (* 88 degrees to either side, then 92. *)
  assert_that (starts_across [ place 7.73 6.13 ]) from_the_player;
  assert_that (starts_across [ place (-7.73) 6.13 ]) from_the_player;
  assert_that (starts_across [ place 7.83 5.72 ]) (near 7.83);
  assert_that (starts_across [ place (-7.83) 5.72 ]) (near (-7.83));
  (* 101 degrees, where the plan itself turns 45. *)
  assert_that
    (taken (Path (path ~x:4. [ place 7.97 4.76 ])))
    (starts_at 0. 4.06);
  (* 66 to the right and 76 back. *)
  assert_that (starts_across [ place 6. 8.; place 6. 16. ]) (near 6.)

let motion = Sv_motion.Motion.on_foot

let test_a_path_already_run _ =
  let laid = taken (Path (path [ place 0. 3. ])) in
  assert_that laid (all_of [ starts_at 0. 0.; ends_at 0. 3. ]);
  (* With no camera to turn, the player runs back. *)
  let stays = { (path [ place 0. 3. ]) with camera = Stays } in
  let from = Estimate.at estimate ~t_ms:4_160. in
  assert_that (taken (Path stays))
    (equal_to
       (Sv_ways.Path_sticks.lay motion ~before:(0., 1.) ~camera:As_it_is
          { stays with from }))

(* The player was found to be right of the origin, the camera turned. *)
let test_what_is_left_from_a_corrected_place _ =
  let estimate =
    Estimate.set_down estimate ~error:0.5 ~t_ms:3_800.
      { x = 2.; y = 3.; heading = 20. }
  in
  let left = [ place 9. 4.; place 9. 12. ] in
  let whole = path ~x:(-6.) ~y:3. (place 0. 3. :: left) in
  let from = Estimate.at estimate ~t_ms:4_160. in
  assert_that
    (snd (on_the_run ~estimate (Path whole)))
    (equal_to
       (Sv_ways.Path_sticks.lay motion ~before:(0., 1.) ~camera:As_it_is
          { whole with from; points = left }))

(* Taken late, it still runs for as long as it was to. *)
let test_a_path_for_a_time _ =
  let timed =
    { (path [ place 0. 3.; place 0. 12. ]) with ending = After_ms 3_000 }
  in
  let laid = taken (Path timed) in
  assert_that
    (Sv_motion.Stick_moves.total_ms laid.moves)
    (equal_to ~printer:string_of_int 3_000);
  assert_that laid (all_of [ starts_at 0. 4.06; ends_at 0. 7.06 ])

let test_a_given_stretch_keeps_its_start _ =
  assert_that
    (taken (Moves [ move 2_000 ]))
    (all_of [ starts_at 0. 3.4; ends_at 0. 5.4 ])

let test_from_a_stand _ =
  let _, laid =
    Taken.from_a_stand estimate ~now:4_000. ~camera:As_it_is
      (Path (path [ place 0. 8. ]))
  in
  assert_that laid (all_of [ starts_at 0. 3.9; ends_at 0. 8. ])

(* {1 What goes out} *)

let from_a_stand ?(camera = Sv_ways.Path_sticks.As_it_is) stretch =
  Taken.from_a_stand estimate ~now:4_000. ~camera stretch

let two_seconds = [ move 2_000 ]

let stretches : Source.stretch list =
  [ Moves two_seconds; Path (path [ place 0. 8. ]) ]

(* It stands for a minute after its moves, which are not among those that run. *)
let test_a_wait_after_it _ =
  let waits_after (stands, (laid : Sv_ways.Path_sticks.laid)) =
    let { Sv_dodging.Walk_stands.runs_ms; stands; _ } = stands in
    assert_that runs_ms
      (equal_to ~printer:string_of_int
         (Sv_motion.Stick_moves.total_ms laid.moves));
    assert_that
      (Sv_motion.Stick_moves.total_ms stands)
      (equal_to ~printer:string_of_int 60_000)
  in
  List.iter (fun stretch -> waits_after (on_the_run stretch)) stretches;
  List.iter (fun stretch -> waits_after (from_a_stand stretch)) stretches

(* A stand at the end of the moves given is part of the wait. *)
let test_a_stand_at_their_end _ =
  let stand = { (move 700) with y = 0. } in
  let given = Source.Moves (two_seconds @ [ stand ]) in
  let runs (stands, (laid : Sv_ways.Path_sticks.laid)) =
    assert_that laid.moves (equal_to two_seconds);
    assert_that
      (Sv_motion.Stick_moves.total_ms stands.Sv_dodging.Walk_stands.stands)
      (equal_to ~printer:string_of_int 60_700)
  in
  runs (on_the_run given);
  runs (from_a_stand given)

let test_moves_that_only_stand _ =
  let given = Source.Moves [ { (move 700) with y = 0. } ] in
  let only_waits (parts, (laid : Sv_ways.Path_sticks.laid)) =
    let { Sv_dodging.Walk_stands.standing; stands; _ } = parts in
    assert_that standing (is true);
    assert_that stands is_empty;
    assert_that
      (Sv_motion.Stick_moves.total_ms laid.moves)
      (equal_to ~printer:string_of_int 60_700)
  in
  only_waits (on_the_run given);
  only_waits (from_a_stand given)

let test_the_camera_is_tilted _ =
  let camera = Sv_ways.Path_sticks.Tilt { by = -6.; from = 24. } in
  let tilts (laid : Sv_ways.Path_sticks.laid) =
    List.exists
      (fun (m : Args.stick_move) -> snd m.right_stick <> 0.)
      laid.moves
  in
  let laid ~camera =
    Taken.from_here estimate ~now:4_000. ~camera two_seconds
    :: List.concat_map
         (fun stretch ->
           [
             snd (on_the_run ~camera stretch);
             snd (from_a_stand ~camera stretch);
           ])
         stretches
  in
  assert_that (List.map tilts (laid ~camera)) (each (is true));
  assert_that (List.map tilts (laid ~camera:As_it_is)) (each (is false))

(* {1 The stick before it} *)

let aside x = { (move ~x 9_000) with y = 0. }

(* At the picture of 3 s it was to run ahead until 3.5 s and then to the right.
   Asked for later, it went to the right from 3.36 s on and to the left from
   4.1 s on, and would go ahead from 4.16 s on. *)
let turned_aside =
  let sent asked_ms from_ms move estimate =
    Estimate.sent estimate { asked_ms; from_ms; moves = [ move ] }
  in
  Made_up_walk.sent ~from_ms:0. [ move 3_500; aside 1. ] standing
  |> sent 3_200. 3_360. (aside 1.)
  |> sent 3_900. 4_100. (aside (-1.))
  |> sent 3_950. 4_160. (move 9_000)

let test_a_path_from_the_stick_of_its_start _ =
  let points = [ place 0. 12. ] in
  let from = Estimate.at turned_aside ~t_ms:4_160. in
  assert_that
    (snd (on_the_run ~estimate:turned_aside (Path (path points))))
    (equal_to
       (Sv_ways.Path_sticks.lay motion ~before:(-1., 0.) ~camera:As_it_is
          { (path points) with from }))

(* Worked out for the sticks as they were then, before the player was found to be
   elsewhere. *)
let test_given_moves_from_those_of_their_picture _ =
  let found : Sv_motion.Goal_walk.pose = { x = 2.; y = 3.; heading = 20. } in
  let turned_aside =
    Estimate.set_down turned_aside ~error:0.5 ~t_ms:3_800. found
  in
  let from =
    Estimate.reckoned turned_aside ~asked_ms:3_000. ~start_ms:3_500.
      ~now_ms:4_000.
  in
  assert_that
    (snd (on_the_run ~estimate:turned_aside (Moves two_seconds)))
    (equal_to
       (Sv_ways.Path_sticks.of_sticks motion ~before:(0., 1.) ~camera:As_it_is
          ~from two_seconds))

(* The old sticks ran 30 degrees to the right, and so will the new ones: the
   line is that of the sticks before they are turned. *)
let test_a_turn_that_goes_on_is_not_in_the_line _ =
  let sin_30 = 0.5 and cos_30 = sqrt 0.75 in
  let aside = { (move ~x:sin_30 9_000) with y = cos_30 } in
  let estimate = sent ~from_ms:0. [ aside ] standing in
  let starts_along ~turned path =
    let line = (snd (on_the_run ~estimate ~turned (Path path))).line in
    (Line.place line (Line.point_at line 0.)).heading
  in
  let there = Estimate.at estimate ~t_ms:4_160. in
  let ahead = path ~x:there.x ~y:there.y [ place there.x (there.y +. 9.) ] in
  assert_that (starts_along ~turned:30. ahead) (float_equal ~epsilon:1. 0.);
  assert_that (starts_along ~turned:0. ahead) (gt (module Float_ord) 10.)

(* Whatever the turn held by then. *)
let test_given_moves_are_laid_as_they_were _ =
  let laid ~turned =
    snd (on_the_run ~estimate:turned_aside ~turned (Moves two_seconds))
  in
  assert_that (laid ~turned:30.) (equal_to (laid ~turned:0.))

let test_a_player_who_stands _ =
  let from = Estimate.at estimate ~t_ms:4_000. in
  let stood = Sv_ways.Path_sticks.of_sticks motion ~before:(0., 0.) in
  let want = equal_to (stood ~camera:As_it_is ~from two_seconds) in
  assert_that (snd (from_a_stand (Moves two_seconds))) want;
  assert_that
    (Taken.from_here estimate ~now:4_000. ~camera:As_it_is two_seconds)
    want;
  assert_that
    (snd (from_a_stand (Path (path [ place 0. 12. ]))))
    (equal_to
       (Sv_ways.Path_sticks.lay motion ~before:(0., 0.) ~camera:As_it_is
          { (path [ place 0. 12. ]) with from }))

let () =
  run_test_tt_main
    ("way taken"
    >::: [
           "from where the player is" >:: test_from_where_the_player_is;
           "a point come too near" >:: test_a_point_come_too_near;
           "how much more it may turn" >:: test_how_much_more_it_may_turn;
           "a path for a time runs all of it" >:: test_a_path_for_a_time;
           "a given stretch keeps its start"
           >:: test_a_given_stretch_keeps_its_start;
           "a path already run is run again or back to its end"
           >:: test_a_path_already_run;
           "what is left, from a corrected place"
           >:: test_what_is_left_from_a_corrected_place;
           "from a stand" >:: test_from_a_stand;
           "a wait after it" >:: test_a_wait_after_it;
           "a stand at their end" >:: test_a_stand_at_their_end;
           "moves that only stand are the wait" >:: test_moves_that_only_stand;
           "the camera is tilted" >:: test_the_camera_is_tilted;
           "a path from the stick of its start"
           >:: test_a_path_from_the_stick_of_its_start;
           "given moves from those of their picture"
           >:: test_given_moves_from_those_of_their_picture;
           "a turn that goes on is not in the line"
           >:: test_a_turn_that_goes_on_is_not_in_the_line;
           "given moves are laid as they were"
           >:: test_given_moves_are_laid_as_they_were;
           "a player who stands" >:: test_a_player_who_stands;
         ])
