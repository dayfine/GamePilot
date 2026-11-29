(* Checkpoint_trials decides, after each run of a checkpoint, whether to run it
   again, pass it or stop. *)

open OUnit2
open Matchers
open Engine_run
open Checkpoint_trials

let policy_of ?runs mode =
  match policy ?runs mode with Ok p -> p | Error e -> failwith e

let verdict_of mode runs = verdict (policy_of mode) runs
let fail at = Failed { at; repeats = false }

(* Re-declared so [ppx_deriving] derives their printers for a mismatch. *)
type verdict = Checkpoint_trials.verdict =
  | Run_again
  | Checkpoint_passed of { passes : int; runs : int }
  | Stopped of string
[@@deriving show]

type attempt_verdict = Checkpoint_trials.attempt_verdict =
  | Attempt_again
  | Run_passed
  | Run_failed of { at : string; repeats : bool; why : string }
[@@deriving show]

let is_verdict = equal_to ~printer:show_verdict

(* A verdict and the run numbers that led to it. *)
let is_decided = equal_to ~printer:[%show: verdict * int list]

let test_two_of_three _ =
  assert_that
    (verdict_of Verification [ Passed; fail "#2 talk"; Passed ])
    (is_verdict (Checkpoint_passed { passes = 2; runs = 3 }))

let test_runs_all_three _ =
  assert_that
    (verdict_of Verification [ Passed; Passed ])
    (is_verdict Run_again)

let test_one_of_three _ =
  assert_that
    (verdict_of Verification [ fail "#1 walk"; Passed; fail "#2 talk" ])
    (is_verdict (Stopped "1 of 3 runs passed, 2 needed"))

let test_same_step_twice _ =
  assert_that
    (verdict_of Verification [ fail "#2 talk"; fail "#2 talk" ])
    (is_verdict (Stopped "hard stop: failed twice in a row at #2 talk"))

let test_repeating_failure _ =
  assert_that
    (verdict_of Verification [ Failed { at = "#1 walk"; repeats = true } ])
    (is_verdict (Stopped "the failure repeats: #1 walk"))

let test_testing_one_pass _ =
  assert_that
    (verdict_of Testing [ Passed ])
    (is_verdict (Checkpoint_passed { passes = 1; runs = 1 }))

let test_too_few_runs _ =
  assert_that
    (policy ~runs:1 Verification)
    (is_error_and_holds
       (equal_to ~printer:(Printf.sprintf "%S")
          "verification needs 2 passes, so at least 2 runs"))

(* Runs whose outcomes come from [outcomes] in turn, until the policy
   decides: the verdict and the run numbers. *)
let until_decided_of mode outcomes =
  let verdict, runs =
    until_decided (policy_of mode) ~trial:snd (fun n ->
        match List.nth outcomes (n - 1) with
        | Some outcome -> Ok (n, outcome)
        | None -> Error (Printf.sprintf "run %d: no folder" n))
  in
  (verdict, List.map fst runs)

let test_until_decided_all_three _ =
  assert_that
    (until_decided_of Verification
       [ Some Passed; Some (fail "#2 talk"); Some Passed ])
    (is_decided (Checkpoint_passed { passes = 2; runs = 3 }, [ 1; 2; 3 ]))

let test_until_decided_hard_stop _ =
  assert_that
    (until_decided_of Verification
       [ Some (fail "#2 talk"); Some (fail "#2 talk"); Some Passed ])
    (is_decided
       (Stopped "hard stop: failed twice in a row at #2 talk", [ 1; 2 ]))

let test_until_decided_no_run _ =
  assert_that
    (until_decided_of Verification [ Some Passed; None ])
    (is_decided (Stopped "run 2: no folder", [ 1 ]))

let lost =
  Attempt_failed
    { at = "#2 verify"; reason = "mail_glitch_not_active"; repeats = false }

let broke =
  Attempt_failed { at = "#1 battle"; reason = "timeout"; repeats = false }

let attempt_case name ~retries list expected =
  name >:: fun _ ->
  assert_that (attempts ~retries list)
    (equal_to ~printer:show_attempt_verdict expected)

let attempt_cases =
  [
    attempt_case "no retries: a pass passes" ~retries:0 [ Attempt_passed ]
      Run_passed;
    attempt_case "no retries: one failure fails the run, not hard" ~retries:0
      [ lost ]
      (Run_failed
         { at = "#2 verify"; repeats = false; why = "failed on all 1 attempts" });
    attempt_case "a failure with retries left: again" ~retries:3 [ lost ]
      Attempt_again;
    attempt_case "a pass after a failure passes the run" ~retries:3
      [ lost; Attempt_passed ] Run_passed;
    attempt_case "a failure that repeats ends the run at once" ~retries:3
      [ Attempt_failed { at = "start"; reason = "stopped"; repeats = true } ]
      (Run_failed { at = "start"; repeats = true; why = "the failure repeats" });
    attempt_case "different failures on every attempt: failed, not hard"
      ~retries:2 [ lost; broke; lost ]
      (Run_failed
         { at = "#2 verify"; repeats = false; why = "failed on all 3 attempts" });
    attempt_case "the same step and reason on every attempt: failed hard"
      ~retries:2 [ lost; lost; lost ]
      (Run_failed
         {
           at = "#2 verify";
           repeats = true;
           why = "failed the same way on all 3 attempts: mail_glitch_not_active";
         });
  ]

let () =
  run_test_tt_main
    ("checkpoint_trials"
    >::: [
           "verification: 2 of 3 passes the checkpoint" >:: test_two_of_three;
           "verification: runs all 3 even after 2 passes, as \
            verify_checkpoint()" >:: test_runs_all_three;
           "verification: 1 of 3 stops" >:: test_one_of_three;
           "the same step failing twice in a row is a hard stop"
           >:: test_same_step_twice;
           "a failure that repeats stops at once" >:: test_repeating_failure;
           "testing: one run, one pass" >:: test_testing_one_pass;
           "verification with fewer runs than passes needed is refused"
           >:: test_too_few_runs;
           "until decided: verification runs all three"
           >:: test_until_decided_all_three;
           "until decided: a hard stop ends the runs"
           >:: test_until_decided_hard_stop;
           "until decided: a run that could not happen stops, as a value"
           >:: test_until_decided_no_run;
           "checkpoint attempts" >::: attempt_cases;
         ])
