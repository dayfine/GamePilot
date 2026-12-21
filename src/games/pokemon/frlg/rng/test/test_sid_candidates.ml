(* Sid_candidates: the wait and the SIDs around the target, against values
   worked out by hand from the fork's formulas (an LCG stepped one by one from
   the TID, the high half of [s0]). *)

open OUnit2
open Matchers
module Sid_candidates = Frlg_rng.Sid_candidates

let int = equal_to ~printer:string_of_int

let pairs =
  equal_to ~printer:(fun l ->
      String.concat "; " (List.map (fun (a, s) -> Printf.sprintf "%d:%d" a s) l))

let listed ~tid ~count =
  List.map
    (fun (c : Sid_candidates.candidate) -> (c.advance, c.sid))
    (Sid_candidates.candidates ~tid ~target_advances:3001 ~count)

let is_ok = function Ok () -> true | Error _ -> false

let candidate_tests =
  [
    ( "3001 advances: 20916 ms from the OK, 7216 ms after the fixed presses"
    >:: fun _ ->
      assert_that
        (Sid_candidates.sid_delay_ms ~target_advances:3001)
        (int 20916);
      assert_that
        (Sid_candidates.timed_wait_ms ~target_advances:3001)
        (int 7216) );
    ( "the least target leaves a wait" >:: fun _ ->
      assert_that
        (Sid_candidates.timed_wait_ms ~target_advances:2275 >= 0)
        (equal_to ~printer:string_of_bool true) );
    ( "TID 15287: five SIDs, 2 apart, centred on 3001" >:: fun _ ->
      assert_that
        (listed ~tid:15287 ~count:5)
        (pairs
           [
             (2997, 60685);
             (2999, 51290);
             (3001, 8743);
             (3003, 56823);
             (3005, 4717);
           ]) );
    ( "TID 33002: one SID, the target's" >:: fun _ ->
      assert_that (listed ~tid:33002 ~count:1) (pairs [ (3001, 50076) ]) );
    ( "an even count starts one step further down" >:: fun _ ->
      assert_that
        (List.map fst (listed ~tid:33002 ~count:2))
        (equal_to
           ~printer:(fun l -> String.concat "; " (List.map string_of_int l))
           [ 2999; 3001 ]) );
    ( "the target must be odd and in range" >:: fun _ ->
      assert_that
        (List.map
           (fun t -> is_ok (Sid_candidates.check_target t))
           [ 3001; 3000; 2273; 2275; 100001 ])
        (equal_to
           ~printer:(fun l -> String.concat "; " (List.map string_of_bool l))
           [ true; false; false; true; false ]) );
    ( "a candidate reads as the fork lists it" >:: fun _ ->
      assert_that
        (Sid_candidates.describe { advance = 3001; sid = 8743 })
        (equal_to ~printer:Fun.id "3001 Advances: 8743") );
  ]

let () = run_test_tt_main ("sid_candidates" >::: candidate_tests)
