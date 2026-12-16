(* Trainer_attackers.plan on FireRed's move data (the committed
   move_powers.txt) and Trainer_battles.damage_script over it, for parties as
   Party_summary reads them. The party is console B's on Route 12
   (2026-11-29, run 08-super-rod testing 3), where the lead's status moves
   looped a trainer battle: a Parasect lead (Spore, Stun Spore, Poison Powder,
   Leech Life), a False Swipe user, a Surf user, a Fly user. *)

open OUnit2
open Matchers
open Frlg_actions
module Choice = Frlg_battle.Attack_choice
module Failure = Pokemon_engine.Failure

let member ?moves slot species : Room_policy.member =
  { slot; species; level = None; moves }

let parasect moves = member 1 "parasect" ~moves
let ints = [%show: int list]

let console_b =
  [
    parasect [ "spore"; "stun-spore"; "poison-powder"; "leech-life" ];
    member 2 "scyther"
      ~moves:[ "false-swipe"; "pursuit"; "focus-energy"; "agility" ];
    member 3 "lapras" ~moves:[ "bite"; "strength"; "surf"; "blizzard" ];
    member 4 "pidgeot" ~moves:[ "wing-attack"; "gust"; "quick-attack"; "fly" ];
  ]

let is_backup ~slot ~move_slots =
  all_of
    [
      field
        (fun (b : Pokemon_battle.Battle_script.backup) -> b.slot)
        (equal_to ~msg:"battle slot" ~printer:string_of_int slot);
      field
        (fun (b : Pokemon_battle.Battle_script.backup) -> b.move_slots)
        (equal_to ~msg:"move slots" ~printer:ints move_slots);
    ]

(* The script's fallback: the lead's slots and the backups. *)
let attacks ~slots ~backups
    (s : Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t) =
  match s.fallback with
  | Attack a ->
      assert_that a.slots (equal_to ~msg:"lead's slots" ~printer:ints slots);
      assert_that a.backups (elements_are backups)
  | Best_of _ | Flee | Stop -> assert_failure "not an attack"

let script party =
  match Trainer_attackers.plan party with
  | Ok plan -> Trainer_battles.damage_script plan
  | Error (c : Failure.cause) -> assert_failure (c.code ^ ": " ^ c.detail)

(* The lead's one attack is Leech Life; the Surf user's Blizzard, Surf,
   Strength, Bite and the Fly user's after it; False Swipe never. *)
let test_lead_uses_its_one_attack _ =
  attacks (script console_b) ~slots:[ 3 ]
    ~backups:
      [
        is_backup ~slot:2 ~move_slots:[ 3; 2; 1; 0 ];
        is_backup ~slot:3 ~move_slots:[ 0; 1; 2; 3 ];
        is_backup ~slot:1 ~move_slots:[ 1 ];
      ]

let test_status_lead_switches _ =
  attacks
    (script
       [
         parasect [ "spore"; "stun-spore"; "poison-powder"; "growth" ];
         member 2 "scyther" ~moves:[ "false-swipe"; "toxic" ];
         member 3 "lapras" ~moves:[ "surf"; "toxic" ];
       ])
    ~slots:[]
    ~backups:[ is_backup ~slot:2 ~move_slots:[ 0 ] ]

let test_nobody_damages _ =
  assert_that
    (Trainer_attackers.plan
       [
         parasect [ "spore"; "stun-spore"; "poison-powder"; "growth" ];
         member 2 "scyther" ~moves:[ "false-swipe"; "toxic" ];
         member 3 "eevee";
       ])
    (is_error_and_holds
       (all_of
          [
            field
              (fun (c : Failure.cause) -> c.code)
              (equal_to ~msg:"code" "no_damaging_move");
            field
              (fun (c : Failure.cause) -> c.detail)
              (contains_substring ~msg:"an unread member knows none"
                 "slot 3: no moves read");
          ]))

let () =
  run_test_tt_main
    ("trainer_attackers"
    >::: [
           "lead_uses_its_one_attack" >:: test_lead_uses_its_one_attack;
           "status_lead_switches" >:: test_status_lead_switches;
           "nobody_damages" >:: test_nobody_damages;
         ])
