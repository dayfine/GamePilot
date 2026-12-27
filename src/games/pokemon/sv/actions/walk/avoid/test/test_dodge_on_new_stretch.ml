(* A new stretch of a walk's sticks in the middle of a dodge: what
   Sv_avoid.Planned_dodge knows, and the way it runs, are as they were. *)
open OUnit2
open Matchers
open Fake_run

let ticks n = List.init n Fun.id

type seen = Sv_avoid.Overworld_camera.pokemon = { ahead : float; side : float }
[@@deriving test_matcher, show]

let near v = float_equal ~epsilon:0.001 v
let same_place (p : seen) = match_seen ~ahead:(near p.ahead) ~side:(near p.side)

(* The walk takes a line that leads elsewhere, by a stick turned this far. *)
let on_a_new_stretch ~stick_deg run =
  let stick = Line.turned stick_deg (0., 1.) in
  let line = Sv_motion.Recorded_path.of_points [ (1., -1.); (4., 2.) ] in
  { run with walk = Line.onto run.walk ~stick line }

let turn run =
  Planned.turn run.plan ~ground:wide ~walk:run.walk ~t_ms:run.at_ms
  |> Option.value ~default:0.

let coming_nearer i = 1.6 -. (float_of_int i *. step_ms /. 1000.)

(* The way run over the ground, not only the number, is as it was. *)
let same_way before after =
  let way run = Pose.heading (Line.pose run.walk) +. turn run in
  assert_that (Float.abs (turn before)) (ge (module Float_ord) 15.);
  assert_that (way after) (near (way before))

let a_dodge_outlives_a_new_stretch _ =
  let see run i = picture run [ (coming_nearer i, 0.1) ] in
  let run = List.fold_left see (start Line.on_line) (ticks 4) in
  let after = on_a_new_stretch ~stick_deg:(-7.) run in
  let seen run = Planned.believed run.plan ~walk:run.walk in
  assert_that (seen run) (size_is 1);
  assert_that (turn after) (near (turn run +. 7.));
  same_way run after

(* The camera bends 20 degrees after the new stretch: the dodge bends too. *)
let a_dodge_outlives_one_on_a_bend _ =
  let see run i = picture run [ (coming_nearer i, 0.1) ] in
  let run = List.fold_left see (start Line.on_line) (ticks 4) in
  let stick = Line.turned (-7.) (0., 1.) in
  let bent run =
    let walk = Line.moved run.walk ~camera_turn:20. ~dt_ms:0. ~deg:0. in
    { run with walk }
  and bent_on run =
    let walk = Line.moved run.walk ~stick ~camera_turn:20. ~dt_ms:0. ~deg:0. in
    { run with walk }
  in
  same_way (bent run) (bent_on (on_a_new_stretch ~stick_deg:(-7.) run))

let a_mark_outlives_a_new_stretch _ =
  let near_one = place (1.4, 0.2) in
  let alert : Sv_avoid.Things_seen.alert =
    { bearing_deg = 8.; under = Some near_one }
  in
  let one run _ =
    look ~ms:50. run { nothing with pokemon = [ near_one ]; alert = Some alert }
  in
  let run = List.fold_left one (start Line.on_line) (ticks 5) in
  let after = on_a_new_stretch ~stick_deg:30. run in
  assert_that (Planned.escaping after.plan ~t_ms:run.at_ms) (equal_to true);
  same_way run after

(* One that walks to the left, seen, then unseen for 0.6 s across the new
   stretch: it is where it would be without one. *)
let a_speed_outlives_a_new_stretch _ =
  let see run i =
    let gone = 0.1 *. float_of_int i in
    picture run [ (3. -. gone, 1.6 -. (0.5 *. gone) -. Line.off_line run.walk) ]
  in
  let run = List.fold_left see (start Line.on_line) (ticks 12) in
  let later run =
    let walk = Line.moved run.walk ~dt_ms:600. ~deg:0. in
    { run with walk; plan = Planned.moved run.plan ~walk ~dt_ms:600. }
  in
  let seen run = Planned.believed run.plan ~walk:run.walk in
  let without = seen (later run)
  and across = later (on_a_new_stretch ~stick_deg:0. run) in
  assert_that without
    (elements_are [ match_seen ~ahead:__ ~side:(lt (module Float_ord) 0.8) ]);
  assert_that (seen across) (elements_are (List.map same_place without))

(* The walk's plane laid anew, two seconds on and a quarter turn round: what is
   believed stands as far from the player as before. *)
let a_plane_laid_anew _ =
  let see run i = picture run [ (coming_nearer i, 0.3) ] in
  let run = List.fold_left see (start Line.on_line) (ticks 4) in
  let from = Pose.player (Line.pose run.walk) in
  let line = Path.of_points [ (0., 0.); (0., 9.) ] in
  let walk = Line.on_path line in
  let onto = Pose.player (Line.pose walk) in
  let plan = Planned.carried run.plan ~from ~onto in
  let before = Planned.believed run.plan ~walk:run.walk in
  assert_that before (size_is 1);
  assert_that
    (Planned.believed plan ~walk)
    (elements_are (List.map same_place before))

(* A quarter turn round while one read too near comes up: how the player ran is
   still known, so it is not taken to walk, and no turn wider than 30 follows. *)
let a_pace_outlives_a_plane_laid_anew _ =
  let laid_anew run =
    let from = Pose.player (Line.pose run.walk) in
    let onto = Pose.player (Line.pose line_to_the_right) in
    {
      run with
      walk = line_to_the_right;
      plan = Planned.carried run.plan ~from ~onto;
    }
  in
  let see (run, wild) i =
    too_near ((if i = 25 then laid_anew run else run), wild) i
  in
  let run, _ = List.fold_left see (start Line.on_line, (3., 0.6)) (ticks 200) in
  assert_that (widest_dodge run) (float_equal 30.)

let () =
  run_test_tt_main
    ("a dodge on a new stretch"
    >::: [
           "a dodge outlives it" >:: a_dodge_outlives_a_new_stretch;
           "a dodge outlives one on a bend" >:: a_dodge_outlives_one_on_a_bend;
           "a mark outlives it" >:: a_mark_outlives_a_new_stretch;
           "a speed outlives it" >:: a_speed_outlives_a_new_stretch;
           "a plane laid anew" >:: a_plane_laid_anew;
           "a pace outlives it" >:: a_pace_outlives_a_plane_laid_anew;
         ])
