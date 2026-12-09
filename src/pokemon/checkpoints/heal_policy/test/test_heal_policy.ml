(* Heal_policy: healing rules, which one heals at an action menu, and the item
   it uses by then. *)

open OUnit2
open Matchers
open Heal_policy

type trigger = Heal_rule.trigger = Poisoned | Hp_yellow | Hp_below
[@@deriving show]

type item_kind = Heal_rule.item_kind = Hp_restore | Poison_cure
[@@deriving show]

type item = Heal_rule.item = Row of int | Kind of item_kind [@@deriving show]

type rule = Heal_rule.t = {
  item : item;
  trigger : trigger;
  max_uses : int;
  stock : int option;
  hp_below : int option;
}
[@@deriving show]

let rule ?stock ?hp_below row trigger max_uses : Heal_rule.t =
  { item = Row row; trigger; max_uses; stock; hp_below }

let kind_rule ?hp_below kind trigger max_uses : Heal_rule.t =
  { item = Kind kind; trigger; max_uses; stock = None; hp_below }

let item_is expected = equal_to ~printer:show_item expected
let picked expected = equal_to ~printer:[%show: int option] expected
let int_is expected = equal_to ~printer:string_of_int expected
let text_is expected = equal_to ~printer:Fun.id expected

(* A Full Heal on row 2 held back while HP is high, then a potion on row 0
   (three in the bag) once HP is under 35%. *)
let limited =
  Heal_tally.make
    [ rule ~hp_below:60 2 Poisoned 2; rule ~stock:3 ~hp_below:35 0 Hp_below 3 ]

let pick_limited ?hp_fraction poisoned =
  Heal_tally.pick ?hp_fraction limited ~poisoned ~hp_low:true

(* A potion on row 0 (one in the bag), a Full Heal on row 2. *)
let potion_then_cure =
  Heal_tally.make [ rule ~stock:1 0 Hp_yellow 1; rule 2 Poisoned 2 ]

let after_potion = Heal_tally.used potion_then_cure 0

let test_names_read_back _ =
  assert_that
    (List.map Heal_rule.trigger_of_name
       [ "poisoned"; "hp_yellow"; "hp_below"; "burned" ])
    (equal_to ~printer:[%show: trigger option list]
       [ Some Poisoned; Some Hp_yellow; Some Hp_below; None ]);
  assert_that
    (List.map Heal_rule.trigger_name [ Poisoned; Hp_yellow; Hp_below ])
    (equal_to ~printer:[%show: string list]
       [ "poisoned"; "hp_yellow"; "hp_below" ])

let test_kind_names_read_back _ =
  assert_that
    (List.map Heal_rule.item_kind_of_name [ "hp"; "poison_cure"; "revive" ])
    (equal_to ~printer:[%show: item_kind option list]
       [ Some Hp_restore; Some Poison_cure; None ]);
  assert_that
    (List.map Heal_rule.item_kind_name [ Hp_restore; Poison_cure ])
    (equal_to ~printer:[%show: string list] [ "hp"; "poison_cure" ])

let test_kind_rule_logged _ =
  assert_that
    (Heal_rule.to_string (kind_rule ~hp_below:60 Poison_cure Poisoned 2))
    (text_is "poison_cure when poisoned (HP under 60%) x2")

let test_rule_logged _ =
  assert_that
    (Heal_rule.to_string (rule ~stock:3 ~hp_below:60 2 Poisoned 2))
    (text_is "row 2 when poisoned (HP under 60%) x2 (stock 3)")

let test_older_max_uses _ =
  assert_that (Heal_rule.of_max_uses 5)
    (equal_to ~printer:[%show: rule list] [ rule 0 Hp_yellow 5 ])

let test_max_uses_zero _ = assert_that (Heal_rule.of_max_uses 0) is_empty

let test_hp_high _ =
  assert_that (pick_limited ~hp_fraction:0.73 false) (picked None)

let test_cure_waits _ =
  assert_that (pick_limited ~hp_fraction:0.73 true) (picked None)

let test_cure _ =
  assert_that (pick_limited ~hp_fraction:0.5 true) (picked (Some 0))

let test_half_hp_not_poisoned _ =
  assert_that (pick_limited ~hp_fraction:0.5 false) (picked None)

let test_potion _ =
  assert_that (pick_limited ~hp_fraction:0.3 false) (picked (Some 1))

let test_no_hp_read _ = assert_that (pick_limited true) (picked None)

let test_plan_order _ =
  assert_that
    (Heal_tally.pick potion_then_cure ~poisoned:true ~hp_low:true)
    (picked (Some 0))

let test_potion_used_up _ =
  assert_that
    (Heal_tally.pick after_potion ~poisoned:true ~hp_low:true)
    (picked (Some 1))

let test_row_moves_up _ =
  assert_that (Heal_tally.item after_potion 1) (item_is (Row 1))

(* A kind rule is the game's to find: the rows a used-up row rule leaves do not
   move it, and it gives no row a stock. *)
let test_kind_stays_kind _ =
  let t =
    Heal_tally.make
      [ rule ~stock:1 0 Hp_yellow 1; kind_rule Poison_cure Poisoned 2 ]
  in
  let t = Heal_tally.used (Heal_tally.used t 1) 0 in
  assert_that (Heal_tally.item t 1) (item_is (Kind Poison_cure))

let test_dropped_only_itself _ =
  assert_that
    (Heal_tally.pick
       (Heal_tally.drop potion_then_cure 0)
       ~poisoned:true ~hp_low:true)
    (picked (Some 1))

let test_dropped_keeps_rows _ =
  assert_that
    (Heal_tally.item (Heal_tally.drop potion_then_cure 0) 1)
    (item_is (Row 2))

let test_most_heals _ = assert_that (Heal_tally.total_uses limited) (int_is 5)

let test_what_rules_read _ =
  let rules = [ rule 2 Poisoned 1; rule ~hp_below:35 0 Hp_below 1 ] in
  assert_that
    ( Heal_tally.reads_status rules,
      Heal_tally.reads_hp rules,
      Heal_tally.reads_hp_fraction rules )
    (equal_to ~printer:[%show: bool * bool * bool] (true, false, true))

let test_describe _ =
  assert_that
    (Heal_tally.describe after_potion 0)
    (text_is "row 0 when hp_yellow x1 (stock 1) (1 used)")

let () =
  run_test_tt_main
    ("heal policy"
    >::: [
           "names read back" >:: test_names_read_back;
           "a rule, as logged" >:: test_rule_logged;
           "item kinds read back" >:: test_kind_names_read_back;
           "a kind rule, as logged" >:: test_kind_rule_logged;
           "a kind rule stays a kind" >:: test_kind_stays_kind;
           "the older heal_max_uses" >:: test_older_max_uses;
           "heal_max_uses 0: no rule" >:: test_max_uses_zero;
           "HP high: nothing heals" >:: test_hp_high;
           "poisoned, HP high: the cure waits" >:: test_cure_waits;
           "poisoned, HP under 60%: the cure" >:: test_cure;
           "HP at 50%, not poisoned: nothing" >:: test_half_hp_not_poisoned;
           "HP under 35%: the potion" >:: test_potion;
           "no HP read: a limited rule waits" >:: test_no_hp_read;
           "plan order: the potion first" >:: test_plan_order;
           "the potion used up: the cure" >:: test_potion_used_up;
           "the potion's row gone: the cure moves up to row 1"
           >:: test_row_moves_up;
           "a dropped rule drops only itself" >:: test_dropped_only_itself;
           "a dropped rule keeps every row" >:: test_dropped_keeps_rows;
           "the most heals" >:: test_most_heals;
           "what the rules read" >:: test_what_rules_read;
           "a rule, logged with its uses" >:: test_describe;
         ])
