(* Unit tests for Move_powers and Attack_choice: a small move table in the
   asset's format stands in for FireRed's (the powers and effects are pret's),
   and the parties are console B's on Route 12 (2026-11-29): a Parasect lead
   knowing only status moves and Leech Life, then members with attacks. *)

open OUnit2
open Matchers
open Frlg_battle

let table_text =
  {|# <slug> <power> <effect>
spore 0 sleep
stun-spore 0 paralyze
poison-powder 0 poison
toxic 0 toxic
growth 0 special-attack-up
leech-life 20 absorb
false-swipe 40 false-swipe
pursuit 40 pursuit
focus-energy 0 focus-energy
agility 0 speed-up-2
bite 60 flinch-hit
strength 80 hit
surf 95 hit
blizzard 120 freeze-hit
explosion 250 explosion
seismic-toss 1 level-damage
tackle 35 hit
growl 0 attack-down
leech-seed 0 leech-seed
vine-whip 35 hit
|}

let table =
  match Move_powers.of_string table_text with
  | Ok t -> t
  | Error e -> failwith e

let member slot moves = { Attack_choice.slot; moves }
let ints = [%show: int list]

let is_attacker ~slot ~move_slots =
  all_of
    [
      field
        (fun (a : Attack_choice.attacker) -> a.slot)
        (equal_to ~msg:"backup's party slot" ~printer:string_of_int slot);
      field
        (fun (a : Attack_choice.attacker) -> a.move_slots)
        (equal_to ~msg:"backup's move slots" ~printer:ints move_slots);
    ]

let has_plan ~lead ~backups =
  is_ok_and_holds
    (all_of
       [
         field
           (fun (p : Attack_choice.plan) -> p.lead)
           (equal_to ~msg:"lead's move slots" ~printer:ints lead);
         field
           (fun (p : Attack_choice.plan) -> p.backups)
           (elements_are backups);
       ])

let spore_lead = member 1 [ "spore"; "stun-spore"; "poison-powder"; "growth" ]

let test_status_lead_switches _ =
  assert_that
    (Attack_choice.choose table
       [
         spore_lead;
         member 2 [ "false-swipe"; "pursuit"; "focus-energy"; "agility" ];
         member 3 [ "bite"; "strength"; "surf"; "blizzard" ];
       ])
    (has_plan ~lead:[]
       ~backups:
         [
           is_attacker ~slot:3 ~move_slots:[ 3; 2; 1; 0 ];
           is_attacker ~slot:2 ~move_slots:[ 1 ];
         ])

let test_one_damaging_move _ =
  assert_that
    (Attack_choice.choose table
       [
         member 1 [ "spore"; "stun-spore"; "poison-powder"; "leech-life" ];
         member 2 [ "toxic"; "agility" ];
       ])
    (has_plan ~lead:[ 3; 0; 1; 2 ] ~backups:[])

let test_nobody_damages _ =
  assert_that
    (Attack_choice.choose table
       [ spore_lead; member 2 [ "false-swipe"; "toxic" ]; member 3 [] ])
    (is_error_and_holds
       (equal_to ~msg:"why"
          "no party member knows a damaging move (slot 1: spore, stun-spore, \
           poison-powder, growth; slot 2: false-swipe, toxic; slot 3: no moves \
           read)"))

let test_never_chosen _ =
  assert_that
    (List.map
       (fun slug ->
         Option.map Attack_choice.damaging (Move_powers.find table slug))
       [
         "false-swipe";
         "explosion";
         "spore";
         "seismic-toss";
         "leech-life";
         "hyper-fang";
       ])
    (equal_to ~msg:"damaging, by move" ~printer:[%show: bool option list]
       [ Some false; Some false; Some false; Some true; Some true; None ])

let test_variable_damage_ranks_last _ =
  assert_that
    (Attack_choice.choose table
       [ member 1 [ "seismic-toss"; "leech-life"; "spore" ] ])
    (has_plan ~lead:[ 1; 0; 2 ] ~backups:[])

(* Console A's Ivysaur on Route 3 (2026-12-20): Tackle disabled and Vine Whip
   out of PP, alone in the party, so Leech Seed and Growl come next. *)
let test_lone_lead_plays_status_moves_last _ =
  assert_that
    (Attack_choice.choose table
       [ member 1 [ "tackle"; "growl"; "leech-seed"; "vine-whip" ] ])
    (has_plan ~lead:[ 0; 3; 1; 2 ] ~backups:[])

let test_backups_before_status_moves _ =
  assert_that
    (Attack_choice.choose table
       [
         member 1 [ "tackle"; "growl"; "leech-seed"; "vine-whip" ];
         member 2 [ "bite" ];
       ])
    (has_plan ~lead:[ 0; 3 ] ~backups:[ is_attacker ~slot:2 ~move_slots:[ 0 ] ])

let test_bad_line _ =
  assert_that
    (Move_powers.of_string "spore 0 sleep\nsurf ninety-five hit\n")
    (is_error_and_holds
       (equal_to ~msg:"names the line" "move power line surf ninety-five hit"))

let leech_lead_party =
  [
    member 1 [ "spore"; "stun-spore"; "poison-powder"; "leech-life" ];
    member 2 [ "false-swipe"; "pursuit"; "focus-energy"; "agility" ];
    member 3 [ "bite"; "strength"; "surf"; "blizzard" ];
  ]

let led_by slot =
  Result.bind
    (Attack_choice.choose table leech_lead_party)
    (Attack_choice.led_by slot)

(* The battler fights first though the lead has an attack, the others after
   it in their order; the lead is not a backup. *)
let test_led_by_battler _ =
  assert_that (led_by 2)
    (has_plan ~lead:[]
       ~backups:
         [
           is_attacker ~slot:2 ~move_slots:[ 1 ];
           is_attacker ~slot:3 ~move_slots:[ 3; 2; 1; 0 ];
         ])

let test_led_by_lead _ =
  assert_that (led_by 1)
    (has_plan ~lead:[ 3 ]
       ~backups:
         [
           is_attacker ~slot:3 ~move_slots:[ 3; 2; 1; 0 ];
           is_attacker ~slot:2 ~move_slots:[ 1 ];
         ])

let test_led_by_no_attack _ =
  assert_that (led_by 5)
    (is_error_and_holds (equal_to ~msg:"why" "slot 5 knows no damaging move"))

let () =
  run_test_tt_main
    ("attack_choice"
    >::: [
           "status_lead_switches" >:: test_status_lead_switches;
           "one_damaging_move" >:: test_one_damaging_move;
           "nobody_damages" >:: test_nobody_damages;
           "never_chosen" >:: test_never_chosen;
           "variable_damage_ranks_last" >:: test_variable_damage_ranks_last;
           "lone_lead_plays_status_moves_last"
           >:: test_lone_lead_plays_status_moves_last;
           "backups_before_status_moves" >:: test_backups_before_status_moves;
           "bad_line" >:: test_bad_line;
           "led_by_battler" >:: test_led_by_battler;
           "led_by_lead" >:: test_led_by_lead;
           "led_by_no_attack" >:: test_led_by_no_attack;
         ])
