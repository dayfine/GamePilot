(* Unit tests for Catch_odds, Type_chart, Move_damage and Species_battle: the
   numbers worked by hand from pret pokefirered's Cmd_handleballthrow,
   CalculateBaseDamage and Cmd_typecalc. *)

open OUnit2
open Matchers
open Frlg_battle

let is_int = equal_to ~printer:string_of_int
let near p = float_equal ~epsilon:1e-6 p

(* Ho-Oh: catch rate 3; 250 max HP, as a Lv 70 one with good IVs. *)
let ho_oh_term hp = Catch_odds.hp_term ~catch_rate:3 ~ball:10 ~hp ~max_hp:250

let ho_oh_p hp status =
  Catch_odds.probability ~catch_rate:3 ~ball:10 ~hp ~max_hp:250 status

let test_hp_term_is_one_or_two _ =
  assert_that (ho_oh_term 250) (is_int 1);
  assert_that (ho_oh_term 126) (is_int 1);
  assert_that (ho_oh_term 125) (is_int 2);
  assert_that (ho_oh_term 1) (is_int 2)

let test_one_hp_no_better_than_half _ =
  assert_that
    (Catch_odds.best_hp ~catch_rate:3 ~ball:10 ~max_hp:250)
    (is_int 125);
  assert_that
    (Catch_odds.best_hp_ratio ~catch_rate:3 ~ball:10 ~max_hp:250)
    (near 0.5)

(* An Ultra Ball (6 before HP) peaks at 5 from 62 HP down; catch rate 45 with a
   x10 ball (45) at 44 from 6 HP of 200 down. *)
let test_ultra_ball_best_hp_is_low _ =
  assert_that
    (Catch_odds.best_hp ~catch_rate:3 ~ball:20 ~max_hp:250)
    (is_int 62);
  assert_that
    (Catch_odds.best_hp ~catch_rate:45 ~ball:10 ~max_hp:200)
    (is_int 6)

let test_shake_thresholds _ =
  let shake = [%show: int option] in
  assert_that
    (Catch_odds.shake_threshold 1)
    (equal_to ~printer:shake (Some 16643));
  assert_that
    (Catch_odds.shake_threshold 4)
    (equal_to ~printer:shake (Some 23301));
  assert_that (Catch_odds.shake_threshold 255) (equal_to ~printer:shake None)

(* Paralysed: 1 x 15/10 = 1 at high HP, 2 x 15/10 = 3 at half. *)
let test_status_odds _ =
  assert_that (ho_oh_p 250 No_status) (near 0.0041591706);
  assert_that (ho_oh_p 200 Poisoned_burned_or_paralysed) (near 0.0041591706);
  assert_that (ho_oh_p 125 Poisoned_burned_or_paralysed) (near 0.0123449255);
  assert_that (ho_oh_p 125 Asleep_or_frozen) (near 0.0159800641);
  assert_that (ho_oh_p 1 Asleep_or_frozen) (near 0.0159800641)

let test_ball_multipliers _ =
  let m = [%show: int option] in
  assert_that
    (Catch_odds.ball_multiplier "luxury-ball")
    (equal_to ~printer:m (Some 10));
  assert_that
    (Catch_odds.ball_multiplier "ultra-ball")
    (equal_to ~printer:m (Some 20));
  assert_that
    (Catch_odds.ball_multiplier "master-ball")
    (equal_to ~printer:m None)

(* Ice on Fire/Flying: the chart's Ice-Flying x2 comes before Ice-Fire x0.5. *)
let test_type_chart_order _ =
  let tenths l = List.map Type_chart.tenths l in
  let ints = equal_to ~printer:[%show: int list] in
  assert_that
    (tenths
       (Type_chart.matchups ~move_type:"ice" ~defender:[ "fire"; "flying" ]))
    (ints [ 20; 5 ]);
  assert_that
    (tenths (Type_chart.matchups ~move_type:"normal" ~defender:[ "ghost" ]))
    (ints [ 0 ]);
  assert_that (Type_chart.is_physical "dark") (equal_to false);
  assert_that (Type_chart.is_physical "bug") (equal_to true)

(* Surf from a 200 Sp. Atk Lv 100 Blastoise on a 250 Sp. Def Ho-Oh:
   200 * 95 * 42 / 250 / 50 = 63, + 2 = 65; x2 crit, x15/10 STAB, x2 type. *)
let surf : Move_damage.hit =
  {
    level = 100;
    attack = 200;
    defense = 250;
    power = 95;
    physical = false;
    stab = true;
    matchups = [ Double ];
  }

let test_damage _ =
  assert_that (Move_damage.damage surf ~crit:false ~roll:100) (is_int 194);
  assert_that (Move_damage.damage surf ~crit:false ~roll:85) (is_int 164);
  assert_that (Move_damage.damage surf ~crit:true ~roll:100) (is_int 390);
  assert_that (Move_damage.range surf)
    (equal_to ~printer:[%show: int * int] (164, 390))

let test_immune_and_least_damage _ =
  let tackle : Move_damage.hit =
    {
      surf with
      attack = 5;
      power = 35;
      physical = true;
      stab = false;
      matchups = [];
    }
  in
  assert_that (Move_damage.damage tackle ~crit:false ~roll:85) (is_int 2);
  assert_that
    (Move_damage.damage
       { tackle with matchups = [ Immune ] }
       ~crit:true ~roll:100)
    (is_int 0);
  assert_that (Move_damage.badge_boost 200) (is_int 220)

let test_species_battle _ =
  let table =
    Species_battle.of_string
      "# x\nho-oh 3 fire flying\nmewtwo 3 psychic psychic\n"
  in
  let types t s =
    Option.map
      (fun (x : Species_battle.species) -> x.types)
      (Result.fold
         ~ok:(fun t -> Species_battle.find t s)
         ~error:(fun _ -> None)
         t)
  in
  let show = [%show: string list option] in
  assert_that (types table "ho-oh")
    (equal_to ~printer:show (Some [ "fire"; "flying" ]));
  assert_that (types table "mewtwo")
    (equal_to ~printer:show (Some [ "psychic" ]));
  assert_that (Species_battle.of_string "ho-oh three fire flying") is_error

let () =
  run_test_tt_main
    ("catch_odds"
    >::: [
           "hp term is one or two" >:: test_hp_term_is_one_or_two;
           "1 HP no better than half" >:: test_one_hp_no_better_than_half;
           "ultra ball best hp is low" >:: test_ultra_ball_best_hp_is_low;
           "shake thresholds" >:: test_shake_thresholds;
           "status odds" >:: test_status_odds;
           "ball multipliers" >:: test_ball_multipliers;
           "type chart order" >:: test_type_chart_order;
           "damage" >:: test_damage;
           "immune and least damage" >:: test_immune_and_least_damage;
           "species battle" >:: test_species_battle;
         ])
