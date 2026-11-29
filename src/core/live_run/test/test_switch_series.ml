(* Typed unit tests for Live_run.Switch_series.ending_of. *)

open OUnit2
open Matchers

type outcome = Passed | Failed of { at : string; reason : string }

let result_of = function
  | Passed -> Ok ()
  | Failed { at; reason } -> Error (at, reason)

(* Re-declared so [ppx_deriving] derives [pp_ending], the printer for a
   mismatch. *)
type ending = Run_record.ending = {
  result : string;
  at : string;
  reason : string;
}
[@@deriving show]

let () =
  run_test_tt_main
    ("switch_series"
    >::: [
           ( "ending_of formats passing outcome" >:: fun _ ->
             assert_that
               (Switch_series.ending_of ~result_of "01-save run 1" Passed)
               (equal_to ~printer:[%show: string * ending]
                  ~msg:"line and ending"
                  ( "PASS 01-save run 1",
                    { Run_record.result = "pass"; at = ""; reason = "" } )) );
           ( "ending_of formats failing outcome" >:: fun _ ->
             assert_that
               (Switch_series.ending_of ~result_of "01-save run 1"
                  (Failed { at = "#1 save"; reason = "timeout" }))
               (equal_to ~printer:[%show: string * ending]
                  ~msg:"line and ending"
                  ( "FAIL 01-save run 1 at #1 save: timeout",
                    {
                      Run_record.result = "fail";
                      at = "#1 save";
                      reason = "timeout";
                    } )) );
         ])
