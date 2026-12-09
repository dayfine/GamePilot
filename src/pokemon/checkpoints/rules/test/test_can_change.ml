(* Pokemon_rules.can_change: which events can make a promise of a change. A
   walk, a Fly and a save make none, except money for a walk that fights on
   the way; anything else (a game action, a battle, a shop) may. *)

open OUnit2
open Matchers
open Pokemon_rules
module P = Engine_postcondition.Postcondition
module E = Engine_rules.Event_action

let water_stone_used =
  P.count "item water-stone" (Engine_postcondition.Count.Gained (-1))
    ~start:(Some 1) ~read:1

let money_spent =
  P.money (Engine_postcondition.Money.Spent 2100) ~start:(Some 4492) ~read:4492

let route ~fight : Action.t =
  Route
    {
      target = { map = "CeladonCity"; tiles = []; facing = None };
      fight_wild = fight;
      fight_trainers = false;
      avoid_holes = true;
      count_tiles = false;
    }

let can doing promise = assert_that (can_change doing promise) (equal_to true)

let cannot doing promise =
  assert_that (can_change doing promise) (equal_to false)

let tests =
  [
    ( "a walk: no item used" >:: fun _ ->
      cannot (E.Game (route ~fight:false)) water_stone_used );
    ( "a walk: no money" >:: fun _ ->
      cannot (E.Game (route ~fight:false)) money_spent );
    ( "a walk that fights: money" >:: fun _ ->
      can (E.Game (route ~fight:true)) money_spent );
    ( "a walk that fights: still no item used" >:: fun _ ->
      cannot (E.Game (route ~fight:true)) water_stone_used );
    ("a Fly: nothing" >:: fun _ -> cannot (E.Named "fly") water_stone_used);
    ("a save: nothing" >:: fun _ -> cannot (E.Builtin Save) money_spent);
    ( "an evolution stone: the item used" >:: fun _ ->
      can (E.Named "use_evolution_stone") water_stone_used );
    ( "a shop: money" >:: fun _ ->
      can
        (E.Game (Shop [ { item = "thunder-stone"; quantity = 1 } ]))
        money_spent );
  ]

let () = run_test_tt_main ("pokemon can_change" >::: tests)
