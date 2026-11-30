(* Runner.run and a promise of a change (20 coins gained): it passes when
   every event that can make it (the rules' can_change: a purchase can, a Fly
   cannot) was skipped, even when a Fly ran; when such an event ran, the
   coins unchanged, it fails. *)

open OUnit2
open Matchers
open Pokemon_engine
open Engine_postcondition

type verdict = Postcondition.verdict = Passed | Failed | Not_checked
[@@deriving show]

type change = Postcondition.change = Count_change | Money_change
[@@deriving show]

type result = Postcondition.result = {
  what : string;
  verdict : verdict;
  detail : string;
  change : change option;
}
[@@deriving test_matcher, show]

(* A purchase that skips once the save holds it. *)
let checkpoint =
  Plan_files.checkpoint_of_events
    [
      {|{"id": "buy", "kind": "game_action", "action": "mart", "args": {}, "skip_if": ["bought"]}|};
      {|{"id": "leave", "kind": "scene", "skip_if": ["bought"]}|};
    ]

(* Dex_evolutions 07's shape: a Fly that runs unless the player is in town,
   the change-making step that skips once the save holds it, and a Fly out.
   Console B, 2026-11-30: with the purchase skipped and the Flies run, its
   promise failed. *)
let fly_buy_fly =
  Plan_files.checkpoint_of_events
    [
      {|{"id": "fly_in", "kind": "game_action", "action": "fly", "args": {}, "skip_if": ["in_town"]}|};
      {|{"id": "buy", "kind": "game_action", "action": "mart", "args": {}, "skip_if": ["bought"]}|};
      {|{"id": "fly_out", "kind": "game_action", "action": "fly", "args": {}}|};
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
    Scripted_game.make
      { Scripted_game.script with actions = [ "mart"; "fly" ]; flags }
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
    ( "07 alone: the purchase skipped, both Flies ran: the promise passes"
    >:: fun _ ->
      assert_that (run ~checkpoint:fly_buy_fly ~flags:[ "bought" ] ()) is_ok );
    ( "in a chain: the Fly in skipped, the purchase ran: the promise fails"
    >:: fun _ ->
      assert_that (run ~checkpoint:fly_buy_fly ~flags:[ "in_town" ] ()) is_error
    );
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
                  ~detail:__
                  ~change:
                    (equal_to ~printer:[%show: change option]
                       (Some Count_change));
              ])) );
  ]

let () = run_test_tt_main ("runner_skipped" >::: tests)
