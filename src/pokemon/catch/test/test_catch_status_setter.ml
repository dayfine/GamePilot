(* Unit tests for the status move used only from its status user. Console B,
   2026-12-10 (lugia-testing-1): Parasect (slot 1, Stun Spore as move 2) had
   fainted before the battle and Scyther led, but FRLG's steps took slot 1 for
   the one on the field: "use move 2" sent Scyther's Pursuit at a shiny Lugia
   nine times as Stun Spore, never a ball. Driven by a scripted fake of a
   battle's game_steps: [true_active] is who the game has on the field,
   [reported_active] who the steps report. *)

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
let is_count = equal_to ~printer:string_of_int

(* Console B's phase1 for Lugia: Parasect in slot 1 with Stun Spore (move 2),
   Scyther in slot 2 with False Swipe (move 1), Blastoise the wall in slot 4;
   no [status_tries], as FRLG's {!Catch_policies.phase1_policy} sets. *)
let lugia_policy : Catch_state.policy =
  {
    status_setter = Some { slot = 1; move_slot = 2; hp_floor = 0.35 };
    fallback_status_setter = None;
    status_tries = None;
    setup = None;
    heavy_chipper = None;
    false_swiper =
      Some { slot = 2; move_slot = 1; require_status = true; hp_floor = 0.35 };
    wall = Some { slot = 4; heal_move_slot = None; hp_floor = 0.35 };
    ball_name = "Luxury Ball";
    fallback_ball = None;
    max_balls = 60;
    foe_hp_target = 0.15;
    foe_hp_rechip = 0.25;
    reapply_status = true;
    max_turns = 80;
    send_in_order = [ 1; 2; 3; 4; 5 ];
    heal_item = false;
    medicines = [];
    heal_reserve = None;
    lasting_status_move = None;
    revives = [];
    status_cures = [];
    chip_plan = None;
  }

type battle = {
  steps : Catch_runner.game_steps;
  commands : unit -> command list;
  logs : unit -> string list;
}

(* A healthy foe at full HP that no status lands on. Scyther's move 2
   (Pursuit) takes 10% of its HP; a switch to a fainted slot is refused. The
   steps report [reported_active ()] as the member on the field. *)
let battle ?(fainted = []) ?reported ~start ~menus () =
  let true_active = ref start in
  let foe_hp = ref 1.0 in
  let menus_left = ref menus in
  let commands = ref [] in
  let logs = ref [] in
  let reported = Option.value ~default:(fun () -> !true_active) reported in
  let execute cmd =
    commands := cmd :: !commands;
    match cmd with
    | Use_move 2 when !true_active = 2 ->
        foe_hp := !foe_hp -. 0.1;
        Ok Catch_runner.Done
    | Switch_to slot when List.mem slot fainted ->
        Ok Catch_runner.Switch_refused
    | Switch_to slot ->
        true_active := slot;
        Ok Catch_runner.Done
    | _ -> Ok Catch_runner.Done
  in
  let next_event () =
    if !menus_left = 0 then Ok (Catch_runner.Unexpected "script ended")
    else (
      decr menus_left;
      Ok
        (Catch_runner.Action_menu
           (Catch_state.observed ~turn:0 ~active_slot:(reported ())
              ~active_hp_ratio:(Some 1.0) ~foe_hp_ratio:(Some !foe_hp)
              ~foe_status:(Some Healthy) ~balls_thrown:0)))
  in
  let b =
    {
      steps = { next_event; execute; send_in = (fun _ -> Ok ()) };
      commands = (fun () -> List.rev !commands);
      logs = (fun () -> List.rev !logs);
    }
  in
  (b, fun line -> logs := line :: !logs)

let count_logs b prefix =
  List.length (List.filter (String.starts_with ~prefix) (b.logs ()))

let gone = "No status user left"

(* The setter known fainted at the start: no status move from Scyther, who
   False Swipes instead; the give-up logged once. *)
let test_setter_fainted_at_start _ =
  let b, log = battle ~start:2 ~menus:4 () in
  ignore
    (Catch_runner.run ~log ~fainted:[ 1 ] b.steps lugia_policy
      : Catch_runner.outcome);
  assert_that (b.commands ())
    (are_commands ~msg:"Scyther swipes, never Pursuit"
       [ Use_move 1; Use_move 1; Use_move 1; Use_move 1 ]);
  assert_that (count_logs b gone) (is_count ~msg:"logged once" 1)

(* The setter fainted but not known: the switch to it is refused, it counts
   as fainted, and Scyther swipes. *)
let test_setter_refused_on_switch _ =
  let b, log = battle ~fainted:[ 1 ] ~start:2 ~menus:3 () in
  ignore (Catch_runner.run ~log b.steps lugia_policy : Catch_runner.outcome);
  assert_that (b.commands ())
    (are_commands ~msg:"refused switch, then the swipes"
       [ Switch_to 1; Use_move 1; Use_move 1 ]);
  assert_that (count_logs b gone) (is_count ~msg:"logged once" 1)

(* The incident: the steps report slot 1 while Scyther is out. The first
   "Stun Spore" hurts the foe, which gives the move up: one Pursuit, then on
   without a status (False Swipe's switch to Scyther), never move 2 again. *)
let test_status_move_that_hurts_is_given_up _ =
  let b, log =
    battle ~fainted:[ 1 ] ~reported:(fun () -> 1) ~start:2 ~menus:4 ()
  in
  ignore (Catch_runner.run ~log b.steps lugia_policy : Catch_runner.outcome);
  let move_2 = List.filter (( = ) (Use_move 2)) (b.commands ()) in
  assert_that (List.length move_2) (is_count ~msg:"one Pursuit only" 1);
  assert_that
    (count_logs b "Status move 2 of slot 1 hurt the foe")
    (is_count ~msg:"the hit logged" 1);
  assert_that (count_logs b gone) (is_count ~msg:"logged once" 1)

(* Parasect on the field, Stun Spore never landing and no [status_tries]: it
   is given up after Status_users.max_status_misses misses in a row, then
   Scyther comes in to swipe. *)
let test_status_misses_bounded _ =
  let n = Status_users.max_status_misses in
  let b, log = battle ~start:1 ~menus:(n + 2) () in
  ignore (Catch_runner.run ~log b.steps lugia_policy : Catch_runner.outcome);
  assert_that (b.commands ())
    (are_commands ~msg:"Stun Spore n times, then the swiper"
       (List.init n (fun _ -> Use_move 2) @ [ Switch_to 2; Use_move 1 ]));
  assert_that (count_logs b gone) (is_count ~msg:"logged once" 1)

let () =
  run_test_tt_main
    ("catch status setter"
    >::: [
           "setter fainted at start" >:: test_setter_fainted_at_start;
           "setter refused on switch" >:: test_setter_refused_on_switch;
           "status move that hurts is given up"
           >:: test_status_move_that_hurts_is_given_up;
           "status misses bounded" >:: test_status_misses_bounded;
         ])
