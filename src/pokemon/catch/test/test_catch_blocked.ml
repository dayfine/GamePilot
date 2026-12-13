(* Unit tests for a move the game blocks for now (Catch_runner.Move_blocked:
   Taunt): the runner keeps it blocked while its member stays in and counts it
   as neither a use nor a miss, and Catch_policy switches the status user out
   to clear it and back in for another try, a bounded number of times. Driven
   by a scripted fake of a battle's game_steps whose execute blocks the status
   move while the status user is taunted, as a shiny Deoxys did to Parasect's Spore. *)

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
   with False Swipe (move 1); [wall] puts Blastoise in slot 3. *)
let pair_policy ?wall () : Catch_state.policy =
  {
    status_setter = Some { slot = 1; move_slot = 1; hp_floor = 0.35 };
    fallback_status_setter = None;
    status_tries = None;
    setup = None;
    heavy_chipper = None;
    false_swiper =
      Some { slot = 2; move_slot = 1; require_status = true; hp_floor = 0.35 };
    wall =
      Option.map
        (fun slot : Catch_state.wall_config ->
          { slot; heal_move_slot = None; hp_floor = 0.35 })
        wall;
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

(* A battle against a foe that Taunts: Spore (slot 1, move 1) is blocked while
   [taunts] says the status user is taunted; a switch moves the active slot.
   Each action menu shows the foe as [foe_status ()] at [foe_hp]. *)
let taunting_battle ~foe_hp ~taunts ~menus ~foe_status =
  let active = ref 1 in
  let menus_left = ref menus in
  let commands = ref [] in
  let steps : Catch_runner.game_steps =
    {
      next_event =
        (fun () ->
          if !menus_left = 0 then Ok (Catch_runner.Unexpected "script ended")
          else (
            decr menus_left;
            Ok
              (Catch_runner.Action_menu
                 (state ~active_slot:!active ~foe_hp (foe_status ())))));
      execute =
        (fun cmd ->
          commands := cmd :: !commands;
          match cmd with
          | Use_move 1 when !active = 1 && taunts () ->
              Ok Catch_runner.Move_blocked
          | Switch_to slot ->
              active := slot;
              Ok Catch_runner.Done
          | _ -> Ok Catch_runner.Done);
      send_in = (fun _ -> Ok ());
    }
  in
  (steps, fun () -> List.rev !commands)

(* Taunted on turn 1: Spore is blocked, Parasect goes out to Scyther and
   back in, and Spore lands; then Scyther comes in to swipe. *)
let test_blocked_status_switches_out_and_back _ =
  let blocks = ref 1 in
  let spore_landed = ref false in
  let taunts () =
    if !blocks > 0 then (
      decr blocks;
      true)
    else (
      spore_landed := true;
      false)
  in
  let foe_status () : Catch_state.foe_status =
    if !spore_landed then Asleep else Healthy
  in
  let steps, commands =
    taunting_battle ~foe_hp:1.0 ~taunts ~menus:5 ~foe_status
  in
  let outcome = Catch_runner.run steps (pair_policy ()) in
  assert_that (commands ())
    (are_commands ~msg:"blocked, out, back in, Spore, then the swiper"
       [ Use_move 1; Switch_to 2; Switch_to 1; Use_move 1; Switch_to 2 ]);
  match outcome with
  | Paused { summary; _ } ->
      assert_that summary.turns
        (equal_to ~msg:"the blocked Spore used no turn" ~printer:string_of_int 4)
  | _ -> assert_failure "expected a pause at the script's end"

(* With a wall, the blocked status user goes out to the wall. *)
let test_blocked_status_goes_to_wall _ =
  let steps, commands =
    taunting_battle ~foe_hp:1.0
      ~taunts:(fun () -> true)
      ~menus:3
      ~foe_status:(fun () -> Healthy)
  in
  ignore
    (Catch_runner.run steps (pair_policy ~wall:3 ()) : Catch_runner.outcome);
  assert_that (commands ())
    (are_commands ~msg:"out to Blastoise, then Parasect back"
       [ Use_move 1; Switch_to 3; Switch_to 1 ])

(* Taunted on every arrival: after [Status_users.max_status_blocks] blocks the
   status user is given up and Scyther swipes the awake foe. *)
let test_blocks_are_bounded _ =
  let steps, commands =
    taunting_battle ~foe_hp:1.0
      ~taunts:(fun () -> true)
      ~menus:12
      ~foe_status:(fun () -> Healthy)
  in
  ignore (Catch_runner.run steps (pair_policy ()) : Catch_runner.outcome);
  let cycle = [ Use_move 1; Switch_to 2; Switch_to 1 ] in
  let cycles = List.concat (List.init 3 (fun _ -> cycle)) in
  assert_that (commands ())
    (are_commands ~msg:"three switch-outs, then on without a status"
       (cycles @ [ Use_move 1; Switch_to 2; Use_move 1 ]))

(* At low foe HP a block is no miss: status does not give way to balls. *)
let test_block_is_no_miss_at_low_hp _ =
  let steps, commands =
    taunting_battle ~foe_hp:0.1
      ~taunts:(fun () -> true)
      ~menus:3
      ~foe_status:(fun () -> Healthy)
  in
  ignore (Catch_runner.run steps (pair_policy ()) : Catch_runner.outcome);
  assert_that (commands ())
    (are_commands ~msg:"out and back in for Spore, no ball"
       [ Use_move 1; Switch_to 2; Switch_to 1 ])

(* The policy alone: a blocked move counts for the member on the field only. *)
let test_policy_reads_blocks _ =
  let policy = pair_policy () in
  let on_field =
    {
      (state ~active_slot:1 ~foe_hp:1.0 Healthy) with
      moves_blocked = [ (1, 1) ];
    }
  in
  assert_that
    (Catch_policy.decide policy on_field)
    (is_command ~msg:"Spore blocked: out to the swiper" (Switch_to 2));
  assert_that
    (Catch_policy.decide policy
       { on_field with status_blocks = Status_users.max_status_blocks })
    (is_command ~msg:"blocked too often: on without status" (Switch_to 2));
  assert_that
    (Catch_policy.decide policy
       {
         (state ~active_slot:2 ~foe_hp:1.0 Healthy) with
         status_blocks = Status_users.max_status_blocks;
       })
    (is_command ~msg:"given up: the swiper swipes" (Use_move 1));
  assert_that
    (Catch_policy.decide policy
       { (state ~active_slot:2 ~foe_hp:1.0 Healthy) with status_blocks = 1 })
    (is_command ~msg:"one block: Parasect back in" (Switch_to 1))

let () =
  run_test_tt_main
    ("catch blocked"
    >::: [
           "blocked status switches out and back"
           >:: test_blocked_status_switches_out_and_back;
           "blocked status goes to wall" >:: test_blocked_status_goes_to_wall;
           "blocks are bounded" >:: test_blocks_are_bounded;
           "block is no miss at low hp" >:: test_block_is_no_miss_at_low_hp;
           "policy reads blocks" >:: test_policy_reads_blocks;
         ])
