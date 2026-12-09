(* Heal_policy: healing rules, which one heals at an action menu, and the row
   its item sits on by then. *)

open Heal_policy

let rule ?stock ?hp_below row trigger max_uses : Heal_rule.t =
  { row; trigger; max_uses; stock; hp_below }

let picked = function None -> "none" | Some i -> string_of_int i

(* A Full Heal on row 2 held back while HP is high, then a potion on row 0
   (three in the bag) once HP is under 35%. *)
let limited =
  Heal_tally.make
    [ rule ~hp_below:60 2 Poisoned 2; rule ~stock:3 ~hp_below:35 0 Hp_below 3 ]

let pick_limited ?hp_fraction poisoned () =
  picked (Heal_tally.pick ?hp_fraction limited ~poisoned ~hp_low:true)

(* A potion on row 0 (one in the bag), a Full Heal on row 2. *)
let potion_then_cure =
  Heal_tally.make [ rule ~stock:1 0 Hp_yellow 1; rule 2 Poisoned 2 ]

let after_potion = Heal_tally.used potion_then_cure 0
let pick t ~poisoned ~hp_low () = picked (Heal_tally.pick t ~poisoned ~hp_low)
let case name input expectation = { Table_test.name; input; expectation }

let cases =
  [
    case "names read back"
      (fun () ->
        String.concat " "
          (List.map
             (fun n ->
               match Heal_rule.trigger_of_name n with
               | Some t -> Heal_rule.trigger_name t
               | None -> "?")
             [ "poisoned"; "hp_yellow"; "hp_below"; "burned" ]))
      "poisoned hp_yellow hp_below ?";
    case "a rule, as logged"
      (fun () -> Heal_rule.to_string (rule ~stock:3 ~hp_below:60 2 Poisoned 2))
      "row 2 when poisoned (HP under 60%) x2 (stock 3)";
    case "the older heal_max_uses"
      (fun () ->
        String.concat "; "
          (List.map Heal_rule.to_string (Heal_rule.of_max_uses 5)))
      "row 0 when hp_yellow x5";
    case "heal_max_uses 0: no rule"
      (fun () -> string_of_int (List.length (Heal_rule.of_max_uses 0)))
      "0";
    case "HP high: nothing heals" (pick_limited ~hp_fraction:0.73 false) "none";
    case "poisoned, HP high: the cure waits"
      (pick_limited ~hp_fraction:0.73 true)
      "none";
    case "poisoned, HP under 60%: the cure"
      (pick_limited ~hp_fraction:0.5 true)
      "0";
    case "HP at 50%, not poisoned: nothing"
      (pick_limited ~hp_fraction:0.5 false)
      "none";
    case "HP under 35%: the potion" (pick_limited ~hp_fraction:0.3 false) "1";
    case "no HP read: a limited rule waits" (pick_limited true) "none";
    case "plan order: the potion first"
      (pick potion_then_cure ~poisoned:true ~hp_low:true)
      "0";
    case "the potion used up: the cure"
      (pick after_potion ~poisoned:true ~hp_low:true)
      "1";
    case "the potion's row gone: the cure moves up to row 1"
      (fun () -> string_of_int (Heal_tally.row after_potion 1))
      "1";
    case "a dropped rule drops only itself"
      (pick (Heal_tally.drop potion_then_cure 0) ~poisoned:true ~hp_low:true)
      "1";
    case "a dropped rule keeps every row"
      (fun () ->
        string_of_int (Heal_tally.row (Heal_tally.drop potion_then_cure 0) 1))
      "2";
    case "the most heals"
      (fun () -> string_of_int (Heal_tally.total_uses limited))
      "5";
    case "what the rules read"
      (fun () ->
        let rules = [ rule 2 Poisoned 1; rule ~hp_below:35 0 Hp_below 1 ] in
        Printf.sprintf "status %b, colour %b, fill %b"
          (Heal_tally.reads_status rules)
          (Heal_tally.reads_hp rules)
          (Heal_tally.reads_hp_fraction rules))
      "status true, colour false, fill true";
    case "a rule, logged with its uses"
      (fun () -> Heal_tally.describe after_potion 0)
      "row 0 when hp_yellow x1 (stock 1) (1 used)";
  ]

let () = Table_test.run "heal policy" cases
