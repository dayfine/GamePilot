(* A walk that dodges, pressed against a rock, turns from it and goes on: played
   through the live race on a scripted daemon ({!Scripted_meadow}). *)

open OUnit2
open Matchers
open Scripted_meadow

let forward hold_ms : Sv_rules.Walk_args.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (0., 0.);
    hold_ms;
    jump = false;
    dash = false;
  }

(* 0.5 to each side of the line, from 3 s on. *)
let boulder = { near = 3.; far = 3.8; left = -0.5; right = 0.5 }
let has part line = Strings.Contains.substring line part
let blocked m = List.filter (has "blocked (") (List.rev m.lines)
let above = gt (module Float_ord)

(* These walks are asked to turn with less of their sticks left than a swap
   takes ({!Sv_motion.Loop_delays.on_console}: 160 ms), and at 160 ms the stick
   rests for the rest of it. Only on a quicker daemon is it never let go; the one
   that dodges too needs its pictures at once. *)
let quick_swap_ms = 60
let runs m ~ms = assert_that (walk m ~wild:Flee_and_go [ forward ms ]) is_ok

(* 120 degrees to the right of straight on, and to the left. *)
let from_it = (0.866, -0.5)
let other_side = (-0.866, -0.5)

let times m (x, y) =
  let near p = Float.hypot (fst p.left -. x) (snd p.left -. y) < 0.1 in
  List.filter near (List.rev m.played)

let first_ms m stick =
  Option.map (fun p -> p.at_ms) (List.nth_opt (times m stick) 0)

let held_ms m stick = frame_ms *. float_of_int (List.length (times m stick))

let pressed_on_a_rock _ =
  let m = make ~swap_ms:quick_swap_ms ~rock:boulder ignore in
  runs m ~ms:9_000;
  assert_that (first_ms m from_it)
    (is_some_and (float_equal ~epsilon:150. 4_150.));
  assert_that (blocked m)
    (elements_are [ contains_substring "to the right at 120 deg" ]);
  assert_that (held_ms m from_it) (float_equal ~epsilon:250. 1_500.);
  assert_that m.world.player.y (above boulder.far);
  assert_that (let_go_ms m) is_empty

let an_open_run_never_turns _ =
  let m = make ignore in
  runs m ~ms:9_000;
  assert_that (blocked m) is_empty

(* The first turn leads into a corner: the other side next, then both for
   longer. *)
let a_wall_to_the_right _ =
  let wall = { near = 3.; far = 3.8; left = -0.9; right = 9. } in
  let m = make ~swap_ms:quick_swap_ms ~rock:wall ignore in
  runs m ~ms:30_000;
  assert_that (held_ms m other_side) (above 1_000.);
  assert_that m.world.player.y (above wall.far);
  assert_that (let_go_ms m) is_empty

(* It stands a little left behind the rock, so the way round it is on the right,
   into the rock. While that turn is asked for nothing else turns the walk. *)
let while_a_dodge_steers _ =
  let rock = { near = 2.2; far = 3.; left = -1.; right = 1.8 } in
  let stays = attacker ~from:{ x = -0.1; y = 4.2 } ~speed:0. () in
  let m =
    make ~swap_ms:quick_swap_ms ~lag_ms:0. ~others:[ stays ] ~rock ignore
  in
  runs m ~ms:12_000;
  let rec before_it = function
    | line :: next :: _ when has "blocked (" next -> Some line
    | _ :: rest -> before_it rest
    | [] -> None
  in
  let lines = List.filter (has "Pokémon dodging") (List.rev m.lines) in
  let turns line = has ": turning " line && not (has "turning 0 deg" line) in
  assert_that (List.nth_opt lines 0)
    (is_some_and (contains_substring ": turning "));
  assert_that
    (Option.map turns (before_it lines))
    (is_some_and (equal_to false));
  assert_that (let_go_ms m) is_empty

(* Pressed for half a second when the battle opens; its opening holds the
   picture still, with the stick pushed on, for 5 s more. The turn from the rock
   comes after the flee. *)
let in_a_battle's_opening _ =
  let rock = { boulder with near = 1. } in
  let m = make ~rock (opens_a_battle ~at:1_500.) in
  runs m ~ms:16_000;
  assert_that
    (List.nth_opt (List.rev m.lines) 0)
    (is_some_and (contains_substring "wild battle interrupted the walk"));
  assert_that (blocked m) (size_is 1)

let () =
  run_test_tt_main
    ("walks from walls"
    >::: [
           "pressed on a rock" >:: pressed_on_a_rock;
           "an open run" >:: an_open_run_never_turns;
           "a wall to the right" >:: a_wall_to_the_right;
           "while a dodge steers" >:: while_a_dodge_steers;
           "a battle opens" >:: in_a_battle's_opening;
         ])
