(* Series_chain tracks continuing-from-pass state across checkpoints, trials,
   rounds, and attempts. Fakes are pure callbacks that record the contexts they
   receive and return scripted pass/fail outcomes. *)

open OUnit2
open Matchers
open Engine_run
open Engine_series
module S = Series_chain

let policy_of mode =
  match Checkpoint_trials.policy mode with Ok p -> p | Error e -> failwith e

(* Re-declared so [ppx_deriving] derives their printers for a mismatch. *)
type 'a item = 'a S.item = {
  value : 'a;
  next : 'a option;
  continuing_from_pass : bool;
}
[@@deriving show]

type verdict = Checkpoint_trials.verdict =
  | Run_again
  | Checkpoint_passed of { passes : int; runs : int }
  | Stopped of string
[@@deriving show]

(* One row of [already_at_start]'s truth table. *)
let already_at_start_case name ~continuing_from_pass ~trial ~attempt expected =
  name >:: fun _ ->
  assert_that
    (S.already_at_start ~continuing_from_pass ~trial ~attempt)
    (equal_to ~printer:string_of_bool ~msg:name expected)

let already_at_start_cases =
  [
    already_at_start_case "cold start (first checkpoint): not already at start"
      ~continuing_from_pass:false ~trial:1 ~attempt:1 false;
    already_at_start_case
      "continuing from pass, trial 1, attempt 1: already at start"
      ~continuing_from_pass:true ~trial:1 ~attempt:1 true;
    already_at_start_case
      "retry after failure (attempt 2): not already at start"
      ~continuing_from_pass:true ~trial:1 ~attempt:2 false;
    already_at_start_case "verification repeat (trial 2): not already at start"
      ~continuing_from_pass:true ~trial:2 ~attempt:1 false;
    already_at_start_case
      "cold start verification repeat (trial 2): not already at start"
      ~continuing_from_pass:false ~trial:2 ~attempt:1 false;
  ]

(* [run_chain] over [items], each passing unless [fails] says otherwise: what
   it returns and the items it visited, in order. *)
let run_chain ?after ?(fails = fun _ -> false) items =
  let seen = ref [] in
  let ok =
    S.run_chain ?after items (fun it ->
        seen := it :: !seen;
        not (fails it))
  in
  (ok, List.rev !seen)

let test_run_chain_empty _ =
  let ok, seen = run_chain [] in
  assert_that ok
    (equal_to ~printer:string_of_bool ~msg:"empty chain returns true" true);
  assert_that seen is_empty

let test_run_chain_all_pass _ =
  let ok, seen = run_chain ~after:"04" [ "01"; "02"; "03" ] in
  assert_that ok
    (equal_to ~printer:string_of_bool ~msg:"passing chain returns true" true);
  assert_that seen
    (equal_to ~printer:[%show: string item list]
       ~msg:"passing chain tracks continuing_from_pass and next"
       [
         { S.value = "01"; next = Some "02"; continuing_from_pass = false };
         { value = "02"; next = Some "03"; continuing_from_pass = true };
         { value = "03"; next = Some "04"; continuing_from_pass = true };
       ])

let test_run_chain_stops_on_failure _ =
  let ok, seen =
    run_chain
      ~fails:(fun (it : string S.item) -> it.value = "02")
      [ "01"; "02"; "03" ]
  in
  assert_that ok
    (equal_to ~printer:string_of_bool ~msg:"failing chain returns false" false);
  assert_that seen
    (equal_to ~printer:[%show: string item list]
       ~msg:"failing chain stops before remaining items"
       [
         { S.value = "01"; next = Some "02"; continuing_from_pass = false };
         { value = "02"; next = Some "03"; continuing_from_pass = true };
       ])

let test_run_trials_verification _ =
  let seen = ref [] in
  let verdict, _ =
    S.run_trials (policy_of Verification) ~continuing_from_pass:true
      ~trial:Fun.id (fun t ->
        (* Simulate attempt 1 on every trial, plus a retry attempt 2 on trial 1. *)
        let a1 = S.trial_already_at_start t ~attempt:1 in
        seen := (t.number, 1, a1) :: !seen;
        if t.number = 1 then
          seen := (t.number, 2, S.trial_already_at_start t ~attempt:2) :: !seen;
        Ok Checkpoint_trials.Passed)
  in
  assert_that verdict
    (equal_to ~printer:show_verdict ~msg:"verification trials pass"
       (Checkpoint_trials.Checkpoint_passed { passes = 3; runs = 3 }));
  assert_that (List.rev !seen)
    (equal_to ~printer:[%show: (int * int * bool) list]
       ~msg:"verification trials: only trial 1 attempt 1 is already at start"
       [ (1, 1, true); (1, 2, false); (2, 1, false); (3, 1, false) ])

let test_run_trials_error_stops _ =
  let seen = ref [] in
  let verdict, _ =
    S.run_trials (policy_of Verification) ~continuing_from_pass:false
      ~trial:Fun.id (fun t ->
        seen := (t.number, 1, S.trial_already_at_start t ~attempt:1) :: !seen;
        if t.number = 2 then Error "no folder" else Ok Checkpoint_trials.Passed)
  in
  assert_that verdict
    (equal_to ~printer:show_verdict ~msg:"trial error stops policy"
       (Checkpoint_trials.Stopped "no folder"));
  assert_that (List.rev !seen)
    (equal_to ~printer:[%show: (int * int * bool) list]
       ~msg:"trial error stops before trial 3"
       [ (1, 1, false); (2, 1, false) ])

(* One row of [verdict_outcome]: whether the checkpoint passed and its line. *)
let verdict_outcome_case name ?note verdict expected =
  name >:: fun _ ->
  assert_that
    (S.verdict_outcome ?note ~id:"01" verdict)
    (equal_to ~printer:[%show: bool * string option] ~msg:name expected)

let verdict_outcome_cases =
  [
    verdict_outcome_case "verdict_outcome passed with note" ~note:" (capped)"
      (Checkpoint_trials.Checkpoint_passed { passes = 3; runs = 3 })
      (true, Some "[Checkpoints] 01: passed (3 of 3 runs) (capped)");
    verdict_outcome_case "verdict_outcome stopped"
      (Checkpoint_trials.Stopped "bad")
      (false, Some "[Checkpoints] 01: stopped: bad");
    verdict_outcome_case "verdict_outcome run_again" Checkpoint_trials.Run_again
      (false, None);
  ]

let () =
  run_test_tt_main
    ("series_chain"
    >::: [
           "already_at_start" >::: already_at_start_cases;
           "run_chain: empty" >:: test_run_chain_empty;
           "run_chain: all pass with ~after" >:: test_run_chain_all_pass;
           "run_chain: stops on failure" >:: test_run_chain_stops_on_failure;
           "run_trials: verification, continuing from a pass"
           >:: test_run_trials_verification;
           "run_trials: an error stops early" >:: test_run_trials_error_stops;
           "verdict_outcome" >::: verdict_outcome_cases;
         ])
