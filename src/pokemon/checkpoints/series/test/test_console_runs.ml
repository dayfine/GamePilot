(* What the runner does around a run on the console: before each run (with or
   without already_at_start), and after it by its outcome, with and without
   saving after a pass, on the Switch and on mGBA. No fakes: pure functions on
   typed values. One OUnit case per row, so a change that breaks several rows
   shows them all. *)

open OUnit2
open Matchers
open Checkpoints_series
module C = Console_runs

(* Re-declared so [ppx_deriving] derives their printers for a mismatch. *)
type outcome = C.outcome =
  | Passed
  | Failed_event
  | Failed_end_check
  | Stopped
  | Needs_takeover
[@@deriving show]

type step = C.step = Return_to_save | Save_in_game | Keep_start_frame
[@@deriving show]

let steps_case name actual expected =
  name >:: fun _ ->
  assert_that (actual ())
    (equal_to ~printer:[%show: step list] ~msg:name expected)

let before_run_cases =
  [
    steps_case "not already at start: back to the last save"
      (fun () -> C.before_run ~already_at_start:false)
      [ C.Return_to_save ];
    steps_case "already at start: skip return to save"
      (fun () -> C.before_run ~already_at_start:true)
      [];
  ]

let after_run_cases =
  [
    steps_case "passed, saving after a pass: save in game, keep the frame"
      (fun () -> C.after_run ~save_after_pass:true C.Passed)
      [ C.Save_in_game; C.Keep_start_frame ];
    steps_case "passed, no save after a pass: nothing"
      (fun () -> C.after_run ~save_after_pass:false C.Passed)
      [];
    steps_case "an event failed: back to the last save, never a save"
      (fun () -> C.after_run ~save_after_pass:true C.Failed_event)
      [ C.Return_to_save ];
    steps_case "an end check failed: back to the last save, never a save"
      (fun () -> C.after_run ~save_after_pass:true C.Failed_end_check)
      [ C.Return_to_save ];
    steps_case "stopped from the watch page: left where it stopped"
      (fun () -> C.after_run ~save_after_pass:true C.Stopped)
      [];
    steps_case "a shiny left for a person: no reset, no save"
      (fun () -> C.after_run ~save_after_pass:true C.Needs_takeover)
      [];
  ]

let emulator_case name ?(save_after_pass = true) ?(partial = false) outcome
    expected =
  steps_case name
    (fun () -> C.after_emulator_run ~save_after_pass ~partial outcome)
    expected

let after_emulator_run_cases =
  [
    emulator_case "passed: save in game (no start frame: mGBA has states)"
      C.Passed [ C.Save_in_game ];
    emulator_case "passed, --no-save-after-pass: nothing" ~save_after_pass:false
      C.Passed [];
    emulator_case "a partial pass (--from-event): never a save" ~partial:true
      C.Passed [];
    emulator_case "an event failed: nothing, the next attempt loads its start"
      C.Failed_event [];
    emulator_case "an end check failed: nothing" C.Failed_end_check [];
    emulator_case "stopped from the watch page: nothing" C.Stopped [];
    emulator_case "a shiny left for a person: no save" C.Needs_takeover [];
  ]

let outcome_case name reason expected =
  name >:: fun _ ->
  assert_that
    (C.outcome_of_failure reason)
    (equal_to ~printer:show_outcome ~msg:name expected)

let outcome_of_failure_cases =
  [
    outcome_case "unmet postconditions are an end check"
      (Unmet_postconditions
         [ Engine_postcondition.Postcondition.not_read "money" ])
      C.Failed_end_check;
    outcome_case "no handler is an event failure" (No_handler "walk")
      C.Failed_event;
    outcome_case "a handler's needs_takeover is a takeover"
      (Handler
         (Pokemon_engine.Failure.cause ~repeats:true
            Pokemon_engine.needs_takeover_code "a shiny in battle"))
      C.Needs_takeover;
    outcome_case "another handler failure is an event failure"
      (Handler (Pokemon_engine.Failure.cause "static_rng_failed" ""))
      C.Failed_event;
  ]

let () =
  run_test_tt_main
    ("console_runs"
    >::: [
           "before run" >::: before_run_cases;
           "after run" >::: after_run_cases;
           "after an emulator run" >::: after_emulator_run_cases;
           "outcome of failure" >::: outcome_of_failure_cases;
         ])
