(* Sv_walk.Talk_refusing_choice: presses A at the overworld to start a talk
   (or, with wait_for_talk, waits for the game's), presses A on each line with
   its advance arrow and never on a box without one, and ends at the overworld
   after the talk. A choice is backed out of with B, B on each line after it,
   and fails with "choice_refused" at the overworld. An A that starts no talk
   within 3 s fails with "no_talk", or with pass_on_no_talk passes as No_talk.
   The talk fails with "overworld_failed" at its limit.

   The lost-run script follows console A's Scarlet frames of 2026-12-11 at
   Glaseado Gym's Snow Slope Run: the staff's talk again, one line with its
   arrow, then the three-row menu beside a box without its arrow.

   Fakes: [fake_game_steps] reads the screen from a script (one read per call,
   the last repeated), and keeps a clock that a press moves 1000 ms and a wait
   moves by its time. It records each press's button. *)

open OUnit2
open Matchers
module M = Sv_walk.Talk_refusing_choice

type dialog = Sv_readers.Dialog_box.t = No_dialog | Printing | Finished
[@@deriving show]

type outcome = M.outcome = Talked | No_talk [@@deriving show]
type seen = { mutable clock : float; mutable presses : string list }

let press_ms = 1000.
let line d : M.screen = { dialog = d; choice = false; overworld = false }
let choice : M.screen = { dialog = Printing; choice = true; overworld = false }

let overworld : M.screen =
  { dialog = No_dialog; choice = false; overworld = true }

let fake_game_steps script =
  let seen = { clock = 0.; presses = [] } in
  let left = ref script in
  let read_screen () =
    match !left with
    | [] -> line No_dialog
    | [ last ] -> last
    | s :: rest ->
        left := rest;
        s
  in
  let press name () =
    seen.presses <- seen.presses @ [ name ];
    seen.clock <- seen.clock +. press_ms
  in
  let steps : M.game_steps =
    {
      read_screen;
      press_a = press "A";
      press_b = press "B";
      wait = (fun ms -> seen.clock <- seen.clock +. float_of_int ms);
      now = (fun () -> seen.clock);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  (steps, seen)

let run ?(wait_for_talk = false) ?(pass_on_no_talk = false) ?(limit_ms = 60_000)
    script =
  let steps, seen = fake_game_steps script in
  let result =
    Result.map_error
      (fun (c : Engine_run.Failure.cause) -> c.code)
      (M.run steps ~wait_for_talk ~pass_on_no_talk ~limit_ms)
  in
  (result, seen)

let outcome_is o = is_ok_and_holds (equal_to ~printer:show_outcome o)

let test_lost_run_menu_backed_out_and_failed _ =
  let result, seen =
    run
      [
        overworld;
        line Printing;
        line Finished;
        choice;
        line No_dialog;
        overworld;
      ]
  in
  assert_that result (is_error_and_holds (equal_to "choice_refused"));
  assert_that seen.presses (equal_to [ "A"; "A"; "B" ])

let test_lines_after_the_choice_get_b _ =
  let result, seen =
    run [ overworld; line Finished; choice; line Finished; overworld ]
  in
  assert_that result (is_error_and_holds (equal_to "choice_refused"));
  assert_that seen.presses (equal_to [ "A"; "A"; "B"; "B" ])

let test_talk_without_choice_passes _ =
  let result, seen =
    run
      [
        overworld;
        line Printing;
        line Finished;
        line Printing;
        line Finished;
        line No_dialog;
        overworld;
      ]
  in
  assert_that result (outcome_is Talked);
  assert_that seen.presses (equal_to [ "A"; "A"; "A" ])

let test_no_talk_after_a_fails _ =
  let result, seen = run [ overworld ] in
  assert_that result (is_error_and_holds (equal_to "no_talk"));
  assert_that seen.presses (equal_to [ "A" ])

let test_no_talk_after_a_passes_when_allowed _ =
  let result, seen = run ~pass_on_no_talk:true [ overworld ] in
  assert_that result (outcome_is No_talk);
  assert_that seen.presses (equal_to [ "A" ])

let test_waited_talk_gets_no_start_a _ =
  (* A run's last frames show the minimap before the game's talk. *)
  let result, seen =
    run ~wait_for_talk:true
      [ overworld; overworld; line No_dialog; line Finished; overworld ]
  in
  assert_that result (outcome_is Talked);
  assert_that seen.presses (equal_to [ "A" ])

let test_choice_beside_an_arrow_gets_no_a _ =
  let result, seen =
    run ~wait_for_talk:true
      [ { dialog = Finished; choice = true; overworld = false }; overworld ]
  in
  assert_that result (is_error_and_holds (equal_to "choice_refused"));
  assert_that seen.presses (equal_to [ "B" ])

let test_no_waited_talk_fails_at_the_limit _ =
  let result, seen = run ~wait_for_talk:true ~limit_ms:5_000 [ overworld ] in
  assert_that result (is_error_and_holds (equal_to "overworld_failed"));
  assert_that seen.presses (equal_to [])

let test_endless_talk_fails_at_the_limit _ =
  let result, _ = run ~limit_ms:5_000 [ line Finished ] in
  assert_that result (is_error_and_holds (equal_to "overworld_failed"))

let () =
  run_test_tt_main
    ("Talk_refusing_choice"
    >::: [
           "a lost run's menu is backed out of and fails"
           >:: test_lost_run_menu_backed_out_and_failed;
           "lines after the choice get B" >:: test_lines_after_the_choice_get_b;
           "a talk without a choice passes" >:: test_talk_without_choice_passes;
           "an A that starts no talk fails" >:: test_no_talk_after_a_fails;
           "an A that starts no talk passes with pass_on_no_talk"
           >:: test_no_talk_after_a_passes_when_allowed;
           "a waited talk gets no starting A"
           >:: test_waited_talk_gets_no_start_a;
           "a choice gets no A, even beside an arrow"
           >:: test_choice_beside_an_arrow_gets_no_a;
           "no waited talk fails at the limit"
           >:: test_no_waited_talk_fails_at_the_limit;
           "an endless talk fails at the limit"
           >:: test_endless_talk_fails_at_the_limit;
         ])
