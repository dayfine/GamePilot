(* Postcondition.nothing_made, over a run's results: when no event that could
   make them ran, a promise of a change from the start (a count gained or used, money spent)
   passes, and every other result stays as it was. *)

open OUnit2
open Matchers
open Engine_postcondition

type verdict = Postcondition.verdict = Passed | Failed | Not_checked
[@@deriving show]

type result = Postcondition.result = {
  what : string;
  verdict : verdict;
  detail : string;
  of_change : bool;
}
[@@deriving test_matcher, show]

let skipped results = List.map Postcondition.nothing_made results
let verdict v = equal_to ~printer:show_verdict v
let nothing_ran = "no event that could make it ran (each skipped)"

let tests =
  [
    ( "a count gained, unmade: passes" >:: fun _ ->
      assert_that
        (skipped
           [ Postcondition.count "coins" (Gained 20) ~start:(Some 50) ~read:50 ])
        (elements_are
           [
             match_result ~what:__ ~verdict:(verdict Passed)
               ~detail:(equal_to ~printer:Fun.id nothing_ran)
               ~of_change:(equal_to true);
           ]) );
    ( "money spent with its start not read: passes" >:: fun _ ->
      assert_that
        (skipped [ Postcondition.money (Spent 100) ~start:None ~read:5 ])
        (elements_are
           [
             match_result ~what:__ ~verdict:(verdict Passed) ~detail:__
               ~of_change:__;
           ]) );
    ( "an exact count is no change: checked as read" >:: fun _ ->
      let exact =
        Postcondition.count "coins" (Exactly 20) ~start:None ~read:50
      in
      assert_that (skipped [ exact ])
        (elements_are [ equal_to ~printer:show_result exact ]) );
    ( "a count gained is a promise of a change" >:: fun _ ->
      assert_that
        (Postcondition.count "coins" (Gained 20) ~start:(Some 50) ~read:70)
        (match_result ~what:__ ~verdict:__ ~detail:__ ~of_change:(equal_to true))
    );
    ( "a floor is not" >:: fun _ ->
      assert_that
        (Postcondition.count "coins" (At_least 1) ~start:None ~read:70)
        (match_result ~what:__ ~verdict:__ ~detail:__
           ~of_change:(equal_to false)) );
  ]

let () = run_test_tt_main ("skipped_promises" >::: tests)
