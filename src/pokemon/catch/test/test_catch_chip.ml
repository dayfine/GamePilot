(* Unit tests for a catch that chips by worked-out damage (Chip_choice):
   Ho-Oh's catch (catch rate 3: no better odds below half HP; it Recovers to
   just above half). Parasect paralyses it, Blastoise comes in as the wall and
   chips with Bite or Strength only while no critical hit can knock it out
   (a small risk with no such move left),
   and takes the balls; no False Swipe. *)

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
let segment = 1.0 /. 12.0
let target = 5.0 /. 12.0

(* A move whose critical hit (1 in 16) takes [most], any other hit [least]. *)
let move ~move_slot ~least ~most : Chip_plan.move =
  let crit = 1.0 /. 16.0 in
  {
    slot = 3;
    move_slot;
    least;
    most;
    hits =
      [
        { share = least; chance = 1.0 -. crit }; { share = most; chance = crit };
      ];
  }

let bite = move ~move_slot:1 ~least:0.10 ~most:0.40
let strength = move ~move_slot:2 ~least:0.25 ~most:0.80

(* Parasect in slot 1 with Stun Spore (move 2), Blastoise the wall in slot 3. *)
let policy ?(ko_risk = 0.05) ?(ko_budget = 0.03) moves : Catch_state.policy =
  {
    status_setter = Some { slot = 1; move_slot = 2; hp_floor = 0.35 };
    fallback_status_setter = None;
    status_tries = None;
    setup = None;
    heavy_chipper = None;
    false_swiper = None;
    wall = Some { slot = 3; heal_move_slot = None; hp_floor = 0.35 };
    ball_name = "Luxury Ball";
    fallback_ball = None;
    max_balls = 60;
    foe_hp_target = target;
    foe_hp_rechip = target;
    reapply_status = true;
    max_turns = 80;
    send_in_order = [ 3; 1; 2 ];
    heal_item = false;
    medicines = [];
    heal_reserve = None;
    lasting_status_move = None;
    revives = [];
    status_cures = [];
    chip_plan =
      Some
        { moves; hp_error = segment; ko_risk; ko_budget; require_status = true };
  }

let ho_oh = policy [ bite; strength ]

let state ?(out = []) ?(spent = 0.0) ~active ~segments status =
  {
    (Catch_state.observed ~turn:1 ~active_slot:active
       ~active_hp_ratio:(Some 1.0)
       ~foe_hp_ratio:(Some (float_of_int segments /. 12.0))
       ~foe_status:(Some status) ~balls_thrown:0)
    with
    moves_out = out;
    ko_risk_spent = spent;
  }

let decide ?(p = ho_oh) ?out ?spent ~active ~segments status =
  Catch_policy.decide p (state ?out ?spent ~active ~segments status)

let test_status_first _ =
  assert_that
    (decide ~active:1 ~segments:12 Healthy)
    (is_command ~msg:"Stun Spore before any chip" (Use_move 2))

(* At full HP both are safe and neither surely reaches 5/12: the strongest. *)
let test_strongest_safe_at_full_hp _ =
  assert_that
    (decide ~active:1 ~segments:12 Paralyzed)
    (is_command ~msg:"Blastoise comes in for Strength" (Switch_to 3));
  assert_that
    (decide ~active:3 ~segments:12 Paralyzed)
    (is_command ~msg:"Strength" (Use_move 2))

(* After a Recover, 7/12 read: the foe may have 6/12, Strength's crit could
   take 0.8: only Bite is safe. *)
let test_only_bite_after_recover _ =
  assert_that
    (decide ~active:3 ~segments:7 Paralyzed)
    (is_command ~msg:"Bite" (Use_move 1))

let test_balls_from_the_wall _ =
  assert_that
    (decide ~active:3 ~segments:5 Paralyzed)
    (is_command ~msg:"at the target: a ball" (Throw_ball "Luxury Ball"));
  assert_that
    (decide ~active:1 ~segments:5 Paralyzed)
    (is_command ~msg:"the wall comes in for the balls" (Switch_to 3))

(* No safe move at all: balls, never False Swipe or a risky hit. *)
let test_no_safe_move_throws _ =
  let p = policy [ move ~move_slot:2 ~least:0.25 ~most:0.95 ] in
  assert_that
    (decide ~p ~active:3 ~segments:9 Paralyzed)
    (is_command ~msg:"a ball" (Throw_ball "Luxury Ball"))

(* Two moves sure to reach the target from full HP: the weaker. *)
let test_weakest_that_reaches _ =
  let weak = move ~move_slot:1 ~least:0.68 ~most:0.75
  and strong = move ~move_slot:2 ~least:0.80 ~most:0.90 in
  assert_that
    (decide ~p:(policy [ strong; weak ]) ~active:3 ~segments:12 Paralyzed)
    (is_command ~msg:"the weaker move" (Use_move 1))

(* Poison or burn hurts the foe each turn: no chip holds an HP floor. *)
(* After a Recover (7/12 read) Strength's critical hit knocks the foe out 1 in
   16: Bite while it has PP, even at a 10% cap; with Bite out, Strength at a
   10% cap while the battle's 3% is not spent, never at 5%. *)
let test_risky_only_when_no_safe_move _ =
  let p = policy ~ko_risk:0.10 [ bite; strength ] and out = [ (3, 1) ] in
  let ball = is_command ~msg:"a ball" (Throw_ball "Luxury Ball") in
  assert_that
    (decide ~p ~active:3 ~segments:7 Paralyzed)
    (is_command ~msg:"Bite is safe" (Use_move 1));
  assert_that
    (decide ~p ~out ~active:3 ~segments:7 Paralyzed)
    (is_command ~msg:"Strength, Bite out" (Use_move 2));
  assert_that
    (decide ~p ~out ~spent:0.0625 ~active:3 ~segments:7 Paralyzed)
    ball;
  assert_that (decide ~out ~active:3 ~segments:7 Paralyzed) ball

(* The battle's chances add up, a safe move's adding none. *)
let test_spend _ =
  let p = policy ~ko_risk:0.10 [ bite; strength ] in
  let lines = ref [] in
  let log l = lines := l :: !lines in
  let at7 = state ~active:3 ~segments:7 Paralyzed in
  let near x = float_equal ~epsilon:1e-9 x in
  assert_that (Chip_choice.spend ~log p at7 (Use_move 1) 0.01) (near 0.01);
  assert_that (Chip_choice.spend ~log p at7 (Use_move 2) 0.01) (near 0.0725);
  assert_that (Chip_choice.spend ~log p at7 (Throw_ball "x") 0.01) (near 0.01);
  assert_that (List.length !lines) (equal_to ~printer:string_of_int 1)

let test_ko_chance _ =
  let near x = float_equal ~epsilon:1e-9 x in
  assert_that (Chip_plan.ko_chance strength 0.9) (near 0.0);
  assert_that (Chip_plan.ko_chance strength 0.5) (near (1.0 /. 16.0));
  assert_that (Chip_plan.ko_chance strength 0.25) (near 1.0);
  assert_that (Chip_plan.ko_chance strength 0.0) (near 1.0)

let test_no_chip_when_hurt_each_turn _ =
  assert_that
    (decide ~active:3 ~segments:12 Other_status)
    (is_command ~msg:"a ball" (Throw_ball "Luxury Ball"))

let test_blocked_move_skipped _ =
  let state =
    {
      (Catch_state.observed ~turn:1 ~active_slot:3 ~active_hp_ratio:(Some 1.0)
         ~foe_hp_ratio:(Some 1.0) ~foe_status:(Some Paralyzed) ~balls_thrown:0)
      with
      moves_blocked = [ (3, 2) ];
    }
  in
  assert_that
    (Catch_policy.decide ho_oh state)
    (is_command ~msg:"Strength blocked: Bite" (Use_move 1))

let () =
  run_test_tt_main
    ("catch_chip"
    >::: [
           "status first" >:: test_status_first;
           "strongest safe at full HP" >:: test_strongest_safe_at_full_hp;
           "only Bite after Recover" >:: test_only_bite_after_recover;
           "balls from the wall" >:: test_balls_from_the_wall;
           "no safe move throws" >:: test_no_safe_move_throws;
           "weakest that reaches" >:: test_weakest_that_reaches;
           "risky only when no safe move" >:: test_risky_only_when_no_safe_move;
           "spend" >:: test_spend;
           "KO chance" >:: test_ko_chance;
           "no chip when hurt each turn" >:: test_no_chip_when_hurt_each_turn;
           "blocked move skipped" >:: test_blocked_move_skipped;
         ])
