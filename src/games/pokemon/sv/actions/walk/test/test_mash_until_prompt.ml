(* Sv_walk.Mash_until_prompt: A is pressed on each line with its advance arrow
   and never on a box without one; a box that stays without its arrow for the
   settle time is the prompt; a line with its arrow, or no box, starts that
   time again; the mash fails with "prompt_failed" at its limit.

   Fakes: [fake_game_steps] reads the dialog box from a script (one read per
   call, the last repeated), and keeps a clock that a press of A moves 1000 ms
   (the fork's press and its wait) and a wait moves by its time. It records
   each press with the clock when it was made. *)

open OUnit2
open Matchers
module P = Sv_walk.Mash_until_prompt

type dialog = Sv_readers.Dialog_box.t = No_dialog | Printing | Finished
[@@deriving show]

type seen = { mutable clock : float; mutable presses : float list }

let press_ms = 1000.

let fake_game_steps script =
  let seen = { clock = 0.; presses = [] } in
  let left = ref script in
  let read_dialog () =
    match !left with
    | [] -> No_dialog
    | [ last ] -> last
    | d :: rest ->
        left := rest;
        d
  in
  let steps : P.game_steps =
    {
      read_dialog;
      press_a =
        (fun () ->
          seen.presses <- seen.presses @ [ seen.clock ];
          seen.clock <- seen.clock +. press_ms);
      wait = (fun ms -> seen.clock <- seen.clock +. float_of_int ms);
      now = (fun () -> seen.clock);
      failed = (fun kind msg -> Engine_run.Failure.cause kind msg);
    }
  in
  (steps, seen)

let run ?(settle_ms = 2_000) ?(limit_ms = 60_000) script =
  let steps, seen = fake_game_steps script in
  let result =
    Result.map_error
      (fun (c : Engine_run.Failure.cause) -> c.code)
      (P.run steps ~settle_ms ~limit_ms)
  in
  (result, seen)

let test_a_on_lines_then_stops_at_prompt _ =
  let result, seen = run [ Finished; Printing; Finished; Printing ] in
  assert_that result (is_ok_and_holds (equal_to ()));
  assert_that (List.length seen.presses) (equal_to ~printer:string_of_int 2)

let test_no_a_on_a_prompt _ =
  let result, seen = run [ Printing ] in
  assert_that result (is_ok_and_holds (equal_to ()));
  assert_that seen.presses (equal_to []);
  (* Arrowless from 0 ms, read every 250 ms: settled at the read at 2000 ms. *)
  assert_that seen.clock (float_equal 2000.)

let test_printing_line_is_not_a_prompt _ =
  (* A line prints for 1 s (four reads), then shows its arrow: A, not a stop. *)
  let result, seen =
    run [ Printing; Printing; Printing; Printing; Finished; Printing ]
  in
  assert_that result (is_ok_and_holds (equal_to ()));
  assert_that seen.presses (equal_to [ 1000. ])

let test_no_box_restarts_the_settle _ =
  (* Arrowless for 1.5 s, the box gone a moment, then arrowless again: the
     settle counts from the box's return at 2000 ms. *)
  let arrowless n = List.init n (fun _ -> Printing) in
  let result, seen = run (arrowless 7 @ [ No_dialog ] @ arrowless 1) in
  assert_that result (is_ok_and_holds (equal_to ()));
  assert_that seen.clock (float_equal 4000.)

let test_fails_at_the_limit _ =
  let result, _ = run ~limit_ms:5_000 [ No_dialog ] in
  assert_that result (is_error_and_holds (equal_to "prompt_failed"))

let test_endless_lines_fail_at_the_limit _ =
  let result, seen = run ~limit_ms:5_000 [ Finished ] in
  assert_that result (is_error_and_holds (equal_to "prompt_failed"));
  assert_that (List.length seen.presses) (equal_to ~printer:string_of_int 6)

let () =
  run_test_tt_main
    ("Mash_until_prompt"
    >::: [
           "A on each line, then stops at the prompt"
           >:: test_a_on_lines_then_stops_at_prompt;
           "no A on a prompt" >:: test_no_a_on_a_prompt;
           "a printing line is not a prompt"
           >:: test_printing_line_is_not_a_prompt;
           "no box starts the settle again" >:: test_no_box_restarts_the_settle;
           "fails at the limit" >:: test_fails_at_the_limit;
           "endless lines fail at the limit"
           >:: test_endless_lines_fail_at_the_limit;
         ])
