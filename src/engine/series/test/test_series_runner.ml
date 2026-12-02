(* Typed tests for Engine_series.Series_runner: chaining, prepare errors,
   trial policy, watch chain progress, on_pass hooks, and override hooks.
   Fakes are pure callbacks with a deterministic counter clock. *)

open OUnit2
open Matchers
open Engine_run
open Engine_series
module R = Series_runner

(* Re-declared so [ppx_test_matcher] derives [match_checkpoint]: a field added
   to [Wire.Watch_run.checkpoint] stops this file compiling until the test says
   what it expects of it. *)
type watch_checkpoint = Wire.Watch_run.checkpoint = {
  id : string;
  state : Wire.Watch_run.state;
  elapsed_ms : int;
}
[@@deriving test_matcher]

(* Re-declared so [ppx_deriving] derives [Watch.show_state], the printer for
   a mismatch; in a module of its own, so its [Passed] and [Failed] do not
   shadow [Checkpoint_trials.run]'s. *)
module Watch = struct
  type state = Wire.Watch_run.state =
    | Pending
    | Current
    | Passed
    | Failed
    | Skipped
  [@@deriving show]
end

type fake_plan = { id : string; note : string }
type fake_run = { trial_no : int; outcome : Checkpoint_trials.run }

let make_clock () =
  let t = ref 1000 in
  fun () ->
    t := !t + 100;
    !t

let policy_of mode =
  match Checkpoint_trials.policy mode with Ok p -> p | Error e -> failwith e

let test_empty_series _ =
  let logs = ref [] in
  let hooks : (string, fake_plan, fake_run) R.hooks =
    {
      entry_id = Fun.id;
      prepare = (fun id ~next:_ -> Ok { id; note = "" });
      run_trial = (fun _ _ ~progress:_ -> Ok { trial_no = 1; outcome = Passed });
      trial_of = (fun r -> r.outcome);
      verdict_note = (fun p -> p.note);
      on_pass = (fun _ ~next:_ _ -> ());
    }
  in
  let passed =
    R.run ~mode:Testing ~policy:(policy_of Testing) ~now_ms:(make_clock ())
      ~log:(fun l -> logs := l :: !logs)
      hooks []
  in
  assert_that passed
    (equal_to ~printer:string_of_bool ~msg:"empty series returns true" true);
  assert_that (List.rev !logs) is_empty

(* 2 checkpoints with ~after: tracks continuing_from_pass, runs 3 trials each,
   passes verdict_note and on_pass runs, updates progress. *)
let test_verification_chain _ =
  let calls = ref [] in
  let passes = ref [] in
  let logs = ref [] in
  let last_wire = ref None in
  let hooks : (string, fake_plan, fake_run) R.hooks =
    {
      entry_id = Fun.id;
      prepare =
        (fun id ~next:_ ->
          Ok { id; note = (if id = "02" then " (capped)" else "") });
      run_trial =
        (fun plan (t : Series_chain.trial) ~progress ->
          calls := (plan.id, t.number, t.continuing_from_pass) :: !calls;
          let _before = progress None in
          let run = { trial_no = t.number; outcome = Passed } in
          last_wire := Some (progress (Some run.outcome));
          Ok run);
      trial_of = (fun r -> r.outcome);
      verdict_note = (fun p -> p.note);
      on_pass =
        (fun plan ~next runs ->
          passes :=
            (plan.id, next, List.map (fun r -> r.trial_no) runs) :: !passes);
    }
  in
  let passed =
    R.run ~mode:Verification ~policy:(policy_of Verification)
      ~now_ms:(make_clock ())
      ~log:(fun l -> logs := l :: !logs)
      ~after:"03" hooks [ "01"; "02" ]
  in
  assert_that passed
    (equal_to ~printer:string_of_bool ~msg:"verification chain passes" true);
  assert_that (List.rev !calls)
    (equal_to ~printer:[%show: (string * int * bool) list]
       ~msg:"verification chain trial calls"
       [
         ("01", 1, false);
         ("01", 2, false);
         ("01", 3, false);
         ("02", 1, true);
         ("02", 2, true);
         ("02", 3, true);
       ]);
  assert_that (List.rev !passes)
    (equal_to ~printer:[%show: (string * string option * int list) list]
       ~msg:"verification chain on_pass records runs and next"
       [ ("01", Some "02", [ 1; 2; 3 ]); ("02", Some "03", [ 1; 2; 3 ]) ]);
  assert_that (List.rev !logs)
    (equal_to ~printer:[%show: string list]
       ~msg:"verification chain logs verdicts with notes"
       [
         "[Checkpoints] 01: passed (3 of 3 runs)";
         "[Checkpoints] 02: passed (3 of 3 runs) (capped)";
       ]);
  (* The watch progress marks both checkpoints passed. *)
  assert_that !last_wire
    (is_some_and
       (field
          (fun (w : Wire.Watch_run.t) -> w.checkpoints)
          (elements_are
             [
               match_watch_checkpoint
                 ~id:(equal_to ~printer:Fun.id "01")
                 ~state:
                   (equal_to ~printer:Watch.show_state Wire.Watch_run.Passed)
                 ~elapsed_ms:__;
               match_watch_checkpoint
                 ~id:(equal_to ~printer:Fun.id "02")
                 ~state:
                   (equal_to ~printer:Watch.show_state Wire.Watch_run.Passed)
                 ~elapsed_ms:__;
             ])))

(* A prepare error stops the chain and logs the error without running the
   remaining items. *)
let test_prepare_error _ =
  let seen = ref [] in
  let logs = ref [] in
  let hooks : (string, fake_plan, fake_run) R.hooks =
    {
      entry_id = Fun.id;
      prepare =
        (fun id ~next:_ ->
          seen := id :: !seen;
          if id = "02" then Error "missing state" else Ok { id; note = "" });
      run_trial =
        (fun _ t ~progress:_ -> Ok { trial_no = t.number; outcome = Passed });
      trial_of = (fun r -> r.outcome);
      verdict_note = (fun _ -> "");
      on_pass = (fun _ ~next:_ _ -> ());
    }
  in
  let passed =
    R.run ~mode:Testing ~policy:(policy_of Testing) ~now_ms:(make_clock ())
      ~log:(fun l -> logs := l :: !logs)
      hooks [ "01"; "02"; "03" ]
  in
  assert_that passed
    (equal_to ~printer:string_of_bool ~msg:"prepare error returns false" false);
  assert_that (List.rev !seen)
    (equal_to ~printer:[%show: string list] ~msg:"prepare error stops before 03"
       [ "01"; "02" ]);
  assert_that (List.rev !logs)
    (equal_to ~printer:[%show: string list]
       ~msg:"prepare error logs checkpoint error"
       [
         "[Checkpoints] 01: passed (1 of 1 runs)";
         "[Checkpoints] 02: missing state";
       ])

(* A trial returning Error stops the trials and the chain. *)
let test_trial_error _ =
  let seen = ref [] in
  let passes = ref [] in
  let hooks : (string, fake_plan, fake_run) R.hooks =
    {
      entry_id = Fun.id;
      prepare = (fun id ~next:_ -> Ok { id; note = "" });
      run_trial =
        (fun plan _ ~progress:_ ->
          seen := plan.id :: !seen;
          Error "folder failed");
      trial_of = (fun r -> r.outcome);
      verdict_note = (fun _ -> "");
      on_pass = (fun plan ~next:_ _ -> passes := plan.id :: !passes);
    }
  in
  let passed =
    R.run ~mode:Testing ~policy:(policy_of Testing) ~now_ms:(make_clock ())
      ~log:(fun _ -> ())
      hooks [ "01"; "02" ]
  in
  assert_that passed
    (equal_to ~printer:string_of_bool ~msg:"trial Error returns false" false);
  assert_that (List.rev !seen)
    (equal_to ~printer:[%show: string list] ~msg:"trial Error does not run 02"
       [ "01" ]);
  assert_that !passes is_empty

(* The override hook handles matching checkpoints and falls back on None. *)
let test_override _ =
  let override_calls = ref [] in
  let standard_passes = ref [] in
  let hooks : (string, fake_plan, fake_run) R.hooks =
    {
      entry_id = Fun.id;
      prepare = (fun id ~next:_ -> Ok { id; note = "" });
      run_trial =
        (fun _ t ~progress:_ -> Ok { trial_no = t.number; outcome = Passed });
      trial_of = (fun r -> r.outcome);
      verdict_note = (fun _ -> "");
      on_pass =
        (fun plan ~next:_ _ -> standard_passes := plan.id :: !standard_passes);
    }
  in
  let override ~chain ~run_trial (plan : fake_plan) ~continuing_from_pass
      ~next:_ =
    if plan.id <> "02-repeat" then None
    else (
      chain := Chain_progress.begin_rounds !chain ~max_rounds:2;
      let res =
        run_trial plan
          { Series_chain.number = 1; continuing_from_pass; passes_so_far = 0 }
      in
      let ok = Result.is_ok res in
      chain := Chain_progress.end_rounds !chain ~passed:ok ~now_ms:2000;
      override_calls := (plan.id, continuing_from_pass, ok) :: !override_calls;
      Some ok)
  in
  let passed =
    R.run ~mode:Testing ~policy:(policy_of Testing) ~now_ms:(make_clock ())
      ~log:(fun _ -> ())
      ~override hooks
      [ "01"; "02-repeat"; "03" ]
  in
  assert_that passed
    (equal_to ~printer:string_of_bool ~msg:"override chain passes" true);
  assert_that !override_calls
    (equal_to ~printer:[%show: (string * bool * bool) list]
       ~msg:"override invoked only for repeating checkpoint"
       [ ("02-repeat", true, true) ]);
  assert_that
    (List.rev !standard_passes)
    (equal_to ~printer:[%show: string list]
       ~msg:"standard checkpoints still call on_pass" [ "01"; "03" ])

(* [run_plans] drives a verification-mode series without custom hooks. *)
let test_run_plans_verification _ =
  let policy = policy_of Verification in
  let calls = ref [] in
  let logs = ref [] in
  let passed =
    R.run_plans ~mode:Verification ~policy ~now_ms:(make_clock ())
      ~log:(fun l -> logs := l :: !logs)
      ~entry_id:(fun p -> p.id)
      ~run_trial:(fun p (t : Series_chain.trial) ->
        let save =
          Series_chain.should_save_end ~policy ~save_after_pass:true t
        in
        let reload = Series_chain.needs_reload t ~attempt:1 in
        calls := (p.id, t.number, reload, save) :: !calls;
        Ok { trial_no = t.number; outcome = Passed })
      ~trial_of:(fun r -> r.outcome)
      [ { id = "01"; note = "" }; { id = "02"; note = "" } ]
  in
  assert_that passed
    (equal_to ~printer:string_of_bool ~msg:"run_plans verification passes" true);
  assert_that (List.rev !calls)
    (equal_to ~printer:[%show: (string * int * bool * bool) list]
       ~msg:
         "run_plans verification reloads trials 2-3 and saves only on trial 3"
       [
         ("01", 1, false, false);
         ("01", 2, true, false);
         ("01", 3, true, true);
         ("02", 1, false, false);
         ("02", 2, true, false);
         ("02", 3, true, true);
       ]);
  assert_that (List.rev !logs)
    (equal_to ~printer:[%show: string list]
       ~msg:"run_plans logs verification verdicts"
       [
         "[Checkpoints] 01: passed (3 of 3 runs)";
         "[Checkpoints] 02: passed (3 of 3 runs)";
       ])

let () =
  run_test_tt_main
    ("series_runner"
    >::: [
           "an empty series passes at once" >:: test_empty_series;
           "a verification chain" >:: test_verification_chain;
           "a prepare error stops the chain" >:: test_prepare_error;
           "a trial error stops the chain" >:: test_trial_error;
           "an override hook" >:: test_override;
           "run_plans in verification mode" >:: test_run_plans_verification;
         ])
