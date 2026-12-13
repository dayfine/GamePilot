(* Unit tests for a foe whose status hurts it each turn (poison, burn; the FRLG
   reader shows them as Other_status with freeze). Console B, 2026-12-09
   (deoxys-testing-3): Parasect's Effect Spore poisoned a shiny Deoxys, the
   catch took the poison for a status, Scyther False Swiped it to 1 HP and
   poison made it faint. Driven by a scripted fake of a battle's game_steps:
   each action menu shows the foe as the script says. *)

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

let are_commands = equal_to ~printer:[%show: command list]
let is_command = equal_to ~printer:show_command

(* Console B's pair: Parasect in slot 1 with Spore (move 1), Scyther in slot 2
   with False Swipe (move 1), Blastoise in slot 3. *)
let pair_policy : Catch_state.policy =
  {
    status_setter = Some { slot = 1; move_slot = 1; hp_floor = 0.35 };
    fallback_status_setter = None;
    status_tries = Some Catch_state.default_status_tries;
    setup = None;
    heavy_chipper = None;
    false_swiper =
      Some { slot = 2; move_slot = 1; require_status = true; hp_floor = 0.35 };
    wall = None;
    ball_name = "Luxury Ball";
    fallback_ball = None;
    max_balls = 60;
    foe_hp_target = 0.15;
    foe_hp_rechip = 0.25;
    reapply_status = true;
    max_turns = 80;
    send_in_order = [ 1; 2; 3 ];
    heal_item = false;
    medicines = [];
    heal_reserve = None;
    lasting_status_move = None;
    revives = [];
    status_cures = [];
    chip_plan = None;
  }

let state ~active_slot ~foe_hp foe_status : Catch_state.t =
  Catch_state.observed ~turn:1 ~active_slot ~active_hp_ratio:(Some 1.0)
    ~foe_hp_ratio:(Some foe_hp) ~foe_status:(Some foe_status) ~balls_thrown:0

(* A battle whose action menus show the foe as [script] lists them, in order
   ([foe HP, status]); a switch moves the active slot; the catch lands after
   the last menu. *)
let scripted_battle script =
  let active = ref 1 in
  let menus = ref script in
  let commands = ref [] in
  let steps : Catch_runner.game_steps =
    {
      next_event =
        (fun () ->
          match !menus with
          | [] -> Ok Catch_runner.Caught
          | (foe_hp, foe_status) :: rest ->
              menus := rest;
              Ok
                (Catch_runner.Action_menu
                   (state ~active_slot:!active ~foe_hp foe_status)));
      execute =
        (fun cmd ->
          commands := cmd :: !commands;
          (match cmd with Switch_to slot -> active := slot | _ -> ());
          Ok Catch_runner.Done);
      send_in = (fun _ -> Ok ());
    }
  in
  (steps, fun () -> List.rev !commands)

(* Spore fails, Deoxys hits Parasect and is poisoned: no swipe, balls. *)
let test_poisoned_foe_gets_balls _ =
  let steps, commands =
    scripted_battle
      [ (1.0, Healthy); (1.0, Other_status); (0.88, Other_status) ]
  in
  ignore (Catch_runner.run steps pair_policy : Catch_runner.outcome);
  assert_that (commands ())
    (are_commands ~msg:"Spore, then balls; Scyther never comes in"
       [ Use_move 1; Throw_ball "Luxury Ball"; Throw_ball "Luxury Ball" ])

(* As before: a paralysed foe is swiped, then balls. *)
let test_paralysed_foe_is_swiped _ =
  let steps, commands =
    scripted_battle
      [ (1.0, Healthy); (1.0, Paralyzed); (1.0, Paralyzed); (0.05, Paralyzed) ]
  in
  ignore (Catch_runner.run steps pair_policy : Catch_runner.outcome);
  assert_that (commands ())
    (are_commands ~msg:"Stun Spore, Scyther in, False Swipe, a ball"
       [ Use_move 1; Switch_to 2; Use_move 1; Throw_ball "Luxury Ball" ])

(* The policy alone: with the False Swiper (or a heavy chipper, or setup) on
   the field, a poisoned foe at full HP still gets a ball. *)
let test_no_chip_on_poisoned_foe _ =
  let poisoned = state ~active_slot:2 ~foe_hp:1.0 Other_status in
  assert_that
    (Catch_policy.decide pair_policy poisoned)
    (is_command ~msg:"no False Swipe on a poisoned foe"
       (Throw_ball "Luxury Ball"));
  let chipper_policy =
    {
      pair_policy with
      heavy_chipper =
        Some
          {
            slot = 3;
            move_slot = 1;
            hp_floor = 0.45;
            foe_hp_floor = 0.30;
            require_status = true;
          };
      setup = Some { slot = 2; move_slot = 2; uses = 2; require_status = true };
    }
  in
  assert_that
    (Catch_policy.decide chipper_policy
       (state ~active_slot:1 ~foe_hp:1.0 Other_status))
    (is_command ~msg:"no switch to a chipper or setup user"
       (Throw_ball "Luxury Ball"))

let () =
  run_test_tt_main
    ("catch damaging status"
    >::: [
           "poisoned foe gets balls" >:: test_poisoned_foe_gets_balls;
           "paralysed foe is swiped" >:: test_paralysed_foe_is_swiped;
           "no chip on poisoned foe" >:: test_no_chip_on_poisoned_foe;
         ])
