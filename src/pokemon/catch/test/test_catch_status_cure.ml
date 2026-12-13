(* Unit tests for curing our member's status (Status_cure): the shiny Raikou
   roamer catch of 2026-12-12 (console B). Raikou's Spark paralysed the Lv100
   Haunter (slot 1: Mean Look, Night Shade, Hypnosis); paralysed, Haunter moved
   after Raikou and lost turns, and each Raikou turn awake may Roar the battle
   away. A cure held is used before any step but the survival heals. *)

open OUnit2
open Matchers
open Pokemon_catch

type command = Catch_state.command =
  | Use_move of int
  | Switch_to of int
  | Throw_ball of string
  | Heal_active
  | Use_medicine of string
  | Use_battle_item of string
  | Revive of { item : string; slot : int }
  | Run_away
  | Pause_for_user of string
[@@deriving show]

let is_command = equal_to ~printer:show_command
let cures = [ "parlyz-heal"; "awakening"; "full-heal"; "full-restore" ]

let policy : Catch_state.policy =
  {
    status_setter = Some { slot = 1; move_slot = 3; hp_floor = 0.0 };
    fallback_status_setter = None;
    status_tries = None;
    setup = Some { slot = 1; move_slot = 1; uses = 1; require_status = false };
    heavy_chipper =
      Some
        {
          slot = 1;
          move_slot = 2;
          hp_floor = 0.0;
          foe_hp_floor = 0.67;
          require_status = false;
        };
    false_swiper = None;
    wall = None;
    ball_name = "luxury-ball";
    fallback_ball = None;
    max_balls = 30;
    foe_hp_target = 0.0;
    foe_hp_rechip = 0.0;
    reapply_status = true;
    max_turns = 130;
    send_in_order = [];
    heal_item = false;
    medicines = [ "max-potion" ];
    heal_reserve = None;
    lasting_status_move = None;
    revives = [];
    status_cures = cures;
    chip_plan = None;
  }

(* Mean Look used, Raikou asleep at 60%: the catch throws balls. *)
let state ?(held = []) ?(hp = 1.0) ?(foe_status = Catch_state.Asleep) active :
    Catch_state.t =
  {
    (Catch_state.observed ~turn:4 ~active_slot:1 ~active_hp_ratio:(Some hp)
       ~foe_hp_ratio:(Some 0.6) ~foe_status:(Some foe_status) ~balls_thrown:2)
    with
    setup_uses_done = 1;
    medicines_left = held;
    active_status = active;
  }

let decide ?(policy = policy) s = Catch_policy.decide policy s

let test_paralysis_cured_first _ =
  assert_that
    (decide
       (state
          ~held:[ ("full-heal", 2); ("parlyz-heal", 3) ]
          (Some Catch_state.Paralyzed)))
    (is_command ~msg:"Parlyz Heal before a ball" (Use_medicine "parlyz-heal"));
  assert_that
    (decide
       (state ~held:[ ("parlyz-heal", 0); ("full-heal", 2) ] (Some Paralyzed)))
    (is_command ~msg:"Full Heal once no Parlyz Heal is left"
       (Use_medicine "full-heal"))

(* The foe awake: the cure still comes before Hypnosis. *)
let test_cure_before_status_move _ =
  assert_that
    (decide
       (state ~foe_status:Healthy ~held:[ ("parlyz-heal", 1) ] (Some Paralyzed)))
    (is_command ~msg:"Parlyz Heal before Hypnosis" (Use_medicine "parlyz-heal"))

let test_none_held_falls_through _ =
  assert_that
    (decide (state ~held:[ ("awakening", 1) ] (Some Paralyzed)))
    (is_command ~msg:"a ball: Awakening cures no paralysis"
       (Throw_ball "luxury-ball"));
  assert_that
    (decide (state (Some Paralyzed)))
    (is_command ~msg:"a ball: nothing held" (Throw_ball "luxury-ball"))

let test_hp_heal_first _ =
  assert_that
    (decide
       (state ~hp:0.4
          ~held:[ ("max-potion", 1); ("parlyz-heal", 1) ]
          (Some Paralyzed)))
    (is_command ~msg:"Max Potion at 40% first" (Use_medicine "max-potion"))

let test_no_cure_when_healthy_or_unread _ =
  let held = [ ("parlyz-heal", 1); ("full-heal", 1) ] in
  assert_that
    (decide (state ~held (Some Healthy)))
    (is_command ~msg:"healthy" (Throw_ball "luxury-ball"));
  assert_that
    (decide (state ~held None))
    (is_command ~msg:"unread" (Throw_ball "luxury-ball"));
  assert_that
    (decide
       ~policy:{ policy with status_cures = [] }
       (state ~held (Some Paralyzed)))
    (is_command ~msg:"no cures listed" (Throw_ball "luxury-ball"))

let test_other_statuses _ =
  assert_that
    (decide
       (state ~held:[ ("parlyz-heal", 1); ("awakening", 1) ] (Some Asleep)))
    (is_command ~msg:"Awakening for sleep" (Use_medicine "awakening"));
  assert_that
    (decide (state ~held:[ ("parlyz-heal", 1) ] (Some Other_status)))
    (is_command ~msg:"poison, burn or freeze: no one-status cure"
       (Throw_ball "luxury-ball"));
  assert_that
    (decide
       (state
          ~held:[ ("parlyz-heal", 1); ("full-restore", 1) ]
          (Some Other_status)))
    (is_command ~msg:"a cure-all" (Use_medicine "full-restore"))

let () =
  run_test_tt_main
    ("catch_status_cure"
    >::: [
           "paralysis cured first" >:: test_paralysis_cured_first;
           "cure before the status move" >:: test_cure_before_status_move;
           "none held falls through" >:: test_none_held_falls_through;
           "HP heal first" >:: test_hp_heal_first;
           "no cure when healthy or unread"
           >:: test_no_cure_when_healthy_or_unread;
           "other statuses" >:: test_other_statuses;
         ])
