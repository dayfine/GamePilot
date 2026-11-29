(* Typed unit tests for Series_daemons.run_name and Series_daemons.format_ending. *)

open OUnit2
open Matchers

(* Re-declared so [ppx_test_matcher] derives [match_ending]: a field added to
   [Run_record.ending] stops this file compiling until each case says what it
   expects of it. *)
type ending = Run_record.ending = {
  result : string;
  at : string;
  reason : string;
}
[@@deriving test_matcher]

let quoted = Printf.sprintf "%S"

let run_name name actual expected =
  name >:: fun _ ->
  assert_that actual (equal_to ~printer:quoted ~msg:name expected)

(* [format_ending] gives the line [line] and the ending [result], [at],
   [reason]. *)
let ending name actual (line, result, at, reason) =
  name >:: fun _ ->
  assert_that actual
    (pair
       (equal_to ~printer:quoted ~msg:(name ^ ": line") line)
       (match_ending
          ~result:(equal_to ~printer:quoted ~msg:(name ^ ": result") result)
          ~at:(equal_to ~printer:quoted ~msg:(name ^ ": at") at)
          ~reason:(equal_to ~printer:quoted ~msg:(name ^ ": reason") reason)))

let () =
  run_test_tt_main
    ("series_daemons_format"
    >::: [
           run_name "run_name default attempt 1 omits attempt"
             (Series_daemons.run_name ~id:"03.02-out" ~n:1 ~attempt:1 ())
             "03.02-out run 1";
           run_name "run_name default attempt > 1 includes attempt"
             (Series_daemons.run_name ~id:"03.02-out" ~n:2 ~attempt:3 ())
             "03.02-out run 2 attempt 3";
           run_name "run_name with attempts=1 omits attempt"
             (Series_daemons.run_name ~unit_name:"run" ~attempts:1
                ~id:"04-grind" ~n:1 ~attempt:1 ())
             "04-grind run 1";
           run_name "run_name with round and attempts>1 formats attempt/total"
             (Series_daemons.run_name ~unit_name:"round" ~attempts:4
                ~id:"05-grind" ~n:3 ~attempt:2 ())
             "05-grind round 3 attempt 2/4";
           ending "format_ending pass without suffix"
             (Series_daemons.format_ending ~name:"03.02 run 1" (Ok ()))
             ("PASS 03.02 run 1", "pass", "", "");
           ending "format_ending pass with suffix"
             (Series_daemons.format_ending ~name:"05-grind round 3"
                ~suffix:" (goal met) (grind capped at 2)" (Ok ()))
             ( "PASS 05-grind round 3 (goal met) (grind capped at 2)",
               "pass",
               "",
               "" );
           ending "format_ending fail without suffix"
             (Series_daemons.format_ending ~name:"03.02 run 1"
                (Error ("#4 walk", "timed out")))
             ( "FAIL 03.02 run 1 at #4 walk: timed out",
               "fail",
               "#4 walk",
               "timed out" );
           ending "format_ending fail with suffix"
             (Series_daemons.format_ending ~name:"05-grind round 1"
                ~suffix:" (grind capped at 2)"
                (Error ("start", "off start")))
             ( "FAIL 05-grind round 1 at start: off start (grind capped at 2)",
               "fail",
               "start",
               "off start" );
         ])
