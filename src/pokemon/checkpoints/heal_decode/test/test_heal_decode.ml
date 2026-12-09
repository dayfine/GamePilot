(* Heal_decode: a battle's healing rules as a plan writes them. *)

open OUnit2
open Matchers

type trigger = Heal_policy.Heal_rule.trigger = Poisoned | Hp_yellow | Hp_below
[@@deriving show]

type item_kind = Heal_policy.Heal_rule.item_kind = Hp_restore | Poison_cure
[@@deriving show]

type item = Heal_policy.Heal_rule.item = Row of int | Kind of item_kind
[@@deriving show]

type rule = Heal_policy.Heal_rule.t = {
  item : item;
  trigger : trigger;
  max_uses : int;
  stock : int option;
  hp_below : int option;
}
[@@deriving show]

let decode json =
  match Yojson.Safe.from_string json with
  | `Assoc args -> Heal_decode.heal_rules ~where:"" args
  | _ -> Error "not an object"

let decodes_to name json expected =
  name >:: fun _ ->
  assert_that (decode json)
    (is_ok_and_holds (equal_to ~printer:[%show: rule list] expected))

let refused name json message =
  name >:: fun _ ->
  assert_that (decode json)
    (is_error_and_holds (equal_to ~printer:Fun.id message))

let () =
  run_test_tt_main
    ("heal decode"
    >::: [
           decodes_to "no heal: no rule" {|{}|} [];
           decodes_to "the older heal_max_uses" {|{"heal_max_uses": 5}|}
             [
               {
                 item = Row 0;
                 trigger = Hp_yellow;
                 max_uses = 5;
                 stock = None;
                 hp_below = None;
               };
             ];
           decodes_to "rules in plan order"
             {|{"heal": [{"row": 2, "when": "poisoned", "max_uses": 2, "hp_below": 60},
                  {"row": 0, "when": "hp_below", "max_uses": 3, "stock": 3, "hp_below": 35}]}|}
             [
               {
                 item = Row 2;
                 trigger = Poisoned;
                 max_uses = 2;
                 stock = None;
                 hp_below = Some 60;
               };
               {
                 item = Row 0;
                 trigger = Hp_below;
                 max_uses = 3;
                 stock = Some 3;
                 hp_below = Some 35;
               };
             ];
           decodes_to "rules by item kind"
             {|{"heal": [{"use": "poison_cure", "when": "poisoned", "max_uses": 2, "hp_below": 60},
                  {"use": "hp", "when": "hp_below", "max_uses": 3, "hp_below": 35}]}|}
             [
               {
                 item = Kind Poison_cure;
                 trigger = Poisoned;
                 max_uses = 2;
                 stock = None;
                 hp_below = Some 60;
               };
               {
                 item = Kind Hp_restore;
                 trigger = Hp_below;
                 max_uses = 3;
                 stock = None;
                 hp_below = Some 35;
               };
             ];
           refused "row and use refused"
             {|{"heal": [{"row": 0, "use": "hp", "when": "poisoned", "max_uses": 1}]}|}
             "heal gives row or use, not both.";
           refused "an unknown use refused"
             {|{"heal": [{"use": "revive", "when": "poisoned", "max_uses": 1}]}|}
             "heal's use must be hp or poison_cure.";
           refused "a stock with use refused"
             {|{"heal": [{"use": "hp", "when": "hp_yellow", "max_uses": 1, "stock": 3}]}|}
             "heal's stock goes with a row, not use.";
           refused "both keys refused" {|{"heal": [], "heal_max_uses": 3}|}
             "give heal or heal_max_uses, not both.";
           refused "hp_below without a percent refused"
             {|{"heal": [{"row": 0, "when": "hp_below", "max_uses": 1}]}|}
             "heal when hp_below needs hp_below.";
           refused "a percent out of range refused"
             {|{"heal": [{"row": 0, "when": "hp_below", "max_uses": 1, "hp_below": 0}]}|}
             "heal's hp_below must be a percent, 1 to 100.";
           refused "an unknown trigger refused"
             {|{"heal": [{"row": 2, "when": "burned", "max_uses": 1}]}|}
             "heal's when must be poisoned, hp_yellow or hp_below.";
           refused "no uses refused"
             {|{"heal": [{"row": 2, "when": "poisoned", "max_uses": 0}]}|}
             "heal's max_uses must be an integer of at least 1.";
           refused "a negative row refused"
             {|{"heal": [{"row": -1, "when": "poisoned", "max_uses": 1}]}|}
             "heal's row must be an integer of at least 0.";
           refused "not a list refused" {|{"heal": {"row": 0}}|}
             "heal must be a list of rule objects.";
           refused "a negative heal_max_uses refused" {|{"heal_max_uses": -1}|}
             "heal_max_uses must be non-negative.";
         ])
