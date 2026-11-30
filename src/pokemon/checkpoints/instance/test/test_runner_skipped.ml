(* Runner.run on a checkpoint whose events that skip all did: its promise of
   a change (20 coins gained) passes, as nothing ran to make it, even when a
   walk with no skip_if ran; the same checkpoint with its events run, the
   coins unchanged, fails on it. *)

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

(* The same, then a walk out that always runs (dex_evolutions 07, console B
   2026-11-30: its Water Stone promise failed with only the walk run). *)
let with_walk =
  Plan_files.checkpoint_of_events
    [
      {|{"id": "buy", "kind": "game_action", "action": "mart", "args": {}, "skip_if": ["bought"]}|};
      {|{"id": "leave", "kind": "scene"}|};
    ]

(* Neither event skips: the walk ran with the purchase. *)
let no_skips =
  Plan_files.checkpoint_of_events
    [
      {|{"id": "buy", "kind": "game_action", "action": "mart", "args": {}}|};
      {|{"id": "leave", "kind": "scene"}|};
    ]

(* The run, the game reading 50 coins at the start and 50 at the end. *)
let run ?(checkpoint = checkpoint) ~flags () =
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
      assert_that (run ~flags:[ "bought" ] ()) is_ok );
    ( "the purchase skipped, a walk with no skip_if ran: the promise passes"
    >:: fun _ ->
      assert_that (run ~checkpoint:with_walk ~flags:[ "bought" ] ()) is_ok );
    ( "no event can skip, they ran and changed nothing: the promise fails"
    >:: fun _ -> assert_that (run ~checkpoint:no_skips ~flags:[] ()) is_error );
    ( "the events ran and changed nothing: the promise fails" >:: fun _ ->
      assert_that
        (Result.map_error unmet (run ~flags:[] ()))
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
