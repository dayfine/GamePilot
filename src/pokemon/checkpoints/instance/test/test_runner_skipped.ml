(* Runner.run on a checkpoint whose events all skip: its promise of a change
   (20 coins gained) passes, as nothing ran to make it; the same checkpoint
   with its events run, the coins unchanged, fails on it. *)

open OUnit2
open Matchers
open Pokemon_engine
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

(* A purchase that skips once the save holds it. *)
let checkpoint =
  Plan_files.checkpoint_of_events
    [
      {|{"id": "buy", "kind": "game_action", "action": "mart", "args": {}, "skip_if": ["bought"]}|};
      {|{"id": "leave", "kind": "scene", "skip_if": ["bought"]}|};
    ]

(* The run, the game reading 50 coins at the start and 50 at the end. *)
let run ~flags =
  let game, _log =
    Scripted_game.make { Scripted_game.script with actions = [ "mart" ]; flags }
  in
  let observed : Postcondition_check.observed =
    {
      Postcondition_check.nothing_read with
      coins = Some 50;
      start =
        { Postcondition_check.nothing_at_start with start_coins = Some 50 };
    }
  in
  let promised = { Postconditions.none with coins = Some (Count.Gained 20) } in
  Runner.run ~end_state:(promised, fun _ -> observed) game checkpoint

let unmet (f : Failure.t) =
  match f.reason with Unmet_postconditions results -> results | _ -> []

let tests =
  [
    ( "every event skipped: the change promised passes" >:: fun _ ->
      assert_that (run ~flags:[ "bought" ]) is_ok );
    ( "the events ran and changed nothing: the promise fails" >:: fun _ ->
      assert_that
        (Result.map_error unmet (run ~flags:[]))
        (is_error_and_holds
           (elements_are
              [
                match_result
                  ~what:(equal_to ~printer:Fun.id "coins")
                  ~verdict:(equal_to ~printer:show_verdict Failed)
                  ~detail:__ ~of_change:(equal_to true);
              ])) );
  ]

let () = run_test_tt_main ("runner_skipped" >::: tests)
