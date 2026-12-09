(* Heal_decode: a battle's healing rules as a plan writes them. *)

let decode json () =
  match Yojson.Safe.from_string json with
  | `Assoc args -> (
      match Heal_decode.heal_rules ~where:"" args with
      | Ok rules ->
          String.concat "; " (List.map Heal_policy.Heal_rule.to_string rules)
      | Error e -> "error: " ^ e)
  | _ -> "not an object"

let case name json expectation =
  { Table_test.name; input = decode json; expectation }

let cases =
  [
    case "no heal: no rule" {|{}|} "";
    case "the older heal_max_uses" {|{"heal_max_uses": 5}|}
      "row 0 when hp_yellow x5";
    case "rules in plan order"
      {|{"heal": [{"row": 2, "when": "poisoned", "max_uses": 2, "hp_below": 60},
                  {"row": 0, "when": "hp_below", "max_uses": 3, "stock": 3, "hp_below": 35}]}|}
      "row 2 when poisoned (HP under 60%) x2; row 0 when hp_below (HP under \
       35%) x3 (stock 3)";
    case "both keys refused" {|{"heal": [], "heal_max_uses": 3}|}
      "error: give heal or heal_max_uses, not both.";
    case "hp_below without a percent refused"
      {|{"heal": [{"row": 0, "when": "hp_below", "max_uses": 1}]}|}
      "error: heal when hp_below needs hp_below.";
    case "a percent out of range refused"
      {|{"heal": [{"row": 0, "when": "hp_below", "max_uses": 1, "hp_below": 0}]}|}
      "error: heal's hp_below must be a percent, 1 to 100.";
    case "an unknown trigger refused"
      {|{"heal": [{"row": 2, "when": "burned", "max_uses": 1}]}|}
      "error: heal's when must be poisoned, hp_yellow or hp_below.";
    case "no uses refused"
      {|{"heal": [{"row": 2, "when": "poisoned", "max_uses": 0}]}|}
      "error: heal's max_uses must be an integer of at least 1.";
    case "a negative row refused"
      {|{"heal": [{"row": -1, "when": "poisoned", "max_uses": 1}]}|}
      "error: heal's row must be an integer of at least 0.";
    case "not a list refused" {|{"heal": {"row": 0}}|}
      "error: heal must be a list of rule objects.";
    case "a negative heal_max_uses refused" {|{"heal_max_uses": -1}|}
      "error: heal_max_uses must be non-negative.";
  ]

let () = Table_test.run "heal decode" cases
