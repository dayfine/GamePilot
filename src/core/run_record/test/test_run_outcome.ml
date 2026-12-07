(* Run_record.outcome_of_run_json: a finished run's checkpoint and ending
   from the run.json the runner writes, and none while it runs. *)

open OUnit2
open Matchers
module R = Run_record

type ending = R.ending = { result : string; at : string; reason : string }
[@@deriving show, test_matcher]

let run : R.run =
  {
    record = { dir = "/runs/2026-12-01-02-x-testing-1"; name = "x" };
    info =
      {
        kind = Checkpoints;
        program = [ ("game", "frlg") ];
        from_id = "01";
        to_id = "02";
        backend = "switch";
        options = [];
      };
    checkpoint = "02";
    mode = "testing";
    started_ms = 1000;
    attempt = None;
    events = None;
  }

let outcome ending =
  R.outcome_of_run_json (R.run_json run ~ended_ms:2000 ending)

let test_running _ = assert_that (outcome None) is_none

let test_failed _ =
  let fail = { result = "fail"; at = "#2 talk"; reason = "no_text" } in
  assert_that (outcome (Some fail))
    (is_some_and (equal_to ~printer:[%show: string * ending] ("02", fail)))

let test_not_an_object _ =
  assert_that (R.outcome_of_run_json (`List [])) is_none

let () =
  run_test_tt_main
    ("run_outcome"
    >::: [
           "none while the run goes on" >:: test_running;
           "a failure: checkpoint, result, event and reason" >:: test_failed;
           "not a JSON object: none" >:: test_not_an_object;
         ])
