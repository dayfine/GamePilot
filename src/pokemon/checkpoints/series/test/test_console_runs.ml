(* What the runner does around a run on the console: before each run (with or
   without already_at_start), and after it by its outcome, with and without
   saving after a pass. No fakes: pure functions on typed values. *)

open OUnit2
open Matchers
open Checkpoints_series
module C = Console_runs

let test_before_run _ =
  assert_that
    (C.before_run ~already_at_start:false)
    (equal_to ~msg:"not already at start: back to the last save"
       [ C.Return_to_save ]);
  assert_that
    (C.before_run ~already_at_start:true)
    (equal_to ~msg:"already at start: skip return to save" [])

let test_after_run _ =
  assert_that
    (C.after_run ~save_after_pass:true C.Passed)
    (equal_to ~msg:"passed, saving after a pass: save in game, keep the frame"
       [ C.Save_in_game; C.Keep_start_frame ]);
  assert_that
    (C.after_run ~save_after_pass:false C.Passed)
    (equal_to ~msg:"passed, no save after a pass: nothing" []);
  assert_that
    (C.after_run ~save_after_pass:true C.Failed_event)
    (equal_to ~msg:"an event failed: back to the last save, never a save"
       [ C.Return_to_save ]);
  assert_that
    (C.after_run ~save_after_pass:true C.Failed_end_check)
    (equal_to ~msg:"an end check failed: back to the last save, never a save"
       [ C.Return_to_save ]);
  assert_that
    (C.after_run ~save_after_pass:true C.Stopped)
    (equal_to ~msg:"stopped from the watch page: left where it stopped" [])

let test_outcome_of_failure _ =
  assert_that
    (C.outcome_of_failure
       (Unmet_postconditions
          [ Engine_postcondition.Postcondition.not_read "money" ]))
    (equal_to ~msg:"unmet postconditions are an end check" C.Failed_end_check);
  assert_that
    (C.outcome_of_failure (No_handler "walk"))
    (equal_to ~msg:"no handler is an event failure" C.Failed_event)

let () =
  run_test_tt_main
    ("console_runs"
    >::: [
           "before run" >:: test_before_run;
           "after run" >:: test_after_run;
           "outcome of failure" >:: test_outcome_of_failure;
         ])
