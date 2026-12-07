(* Unit tests for Pokemon_catch (Catch_policy and Catch_runner).
   Fakes stand in for a live battle's game_steps: a scripted queue of battle
   events paired with a recorder of every Catch_state.command and forced
   send-in slot, verifying whole-value outcomes and command traces without
   driving a console. *)

open OUnit2
open Matchers
open Pokemon_catch

(* Re-declared so [ppx_test_matcher] derives [match_summary]: a field added to
   [Catch_runner.summary] stops this file compiling until each use says what it
   expects of it. It, [Outcome.t] and [command] also derive [show], the
   printers for a mismatch. *)
type summary = Catch_runner.summary = {
  turns : int;
  balls_thrown : int;
  switches : int;
  heals : int;
}
[@@deriving test_matcher, show]

(* In a module of its own, so its constructors do not shadow
   [Catch_runner.event]'s. *)
module Outcome = struct
  type t = Catch_runner.outcome =
    | Caught of summary
    | No_balls of summary
    | Foe_ended of summary
    | Foe_fainted of summary
    | Paused of { reason : string; summary : summary }
    | Failed of { reason : string; summary : summary }
  [@@deriving show]
end

type command = Catch_state.command =
  | Use_move of int
  | Switch_to of int
  | Throw_ball of string
  | Heal_active
  | Use_medicine of string
  | Pause_for_user of string
[@@deriving show]

type recorded_action = Cmd of command | Send_in of int [@@deriving show]

let is_outcome = equal_to ~printer:Outcome.show
let is_command = equal_to ~printer:show_command
let are_actions = equal_to ~printer:[%show: recorded_action list]

let fake_game_steps events =
  let queue = Queue.of_seq (List.to_seq events) in
  let actions = ref [] in
  let steps : Catch_runner.game_steps =
    {
      next_event =
        (fun () ->
          match Queue.take_opt queue with
          | Some ev -> Ok ev
          | None -> Ok (Catch_runner.Unexpected "script exhausted"));
      execute =
        (fun cmd ->
          actions := Cmd cmd :: !actions;
          Ok Catch_runner.Done);
      send_in =
        (fun slot ->
          actions := Send_in slot :: !actions;
          Ok ());
    }
  in
  (steps, fun () -> List.rev !actions)

let kyogre_policy : Catch_state.policy =
  {
    status_setter = Some { slot = 2; move_slot = 1; hp_floor = 0.35 };
    setup = None;
    heavy_chipper = None;
    false_swiper =
      Some { slot = 5; move_slot = 2; require_status = true; hp_floor = 0.40 };
    wall = Some { slot = 3; heal_move_slot = Some 4; hp_floor = 0.45 };
    ball_name = "Luxury Ball";
    fallback_ball = None;
    first_ball_on_other_status = None;
    max_balls = 50;
    foe_hp_target = 0.15;
    foe_hp_rechip = 0.35;
    reapply_status = true;
    fallback_status_setter = None;
    status_tries = Some Catch_state.default_status_tries;
    max_turns = 80;
    send_in_order = [ 3; 2; 5 ];
    heal_item = true;
    medicines = [];
    heal_reserve = None;
  }

let groudon_policy : Catch_state.policy =
  {
    status_setter = Some { slot = 2; move_slot = 1; hp_floor = 0.35 };
    setup = None;
    heavy_chipper = None;
    false_swiper =
      Some { slot = 5; move_slot = 2; require_status = true; hp_floor = 0.40 };
    wall = Some { slot = 6; heal_move_slot = None; hp_floor = 0.40 };
    ball_name = "Luxury Ball";
    fallback_ball = None;
    first_ball_on_other_status = None;
    max_balls = 3;
    foe_hp_target = 0.15;
    foe_hp_rechip = 0.40;
    reapply_status = true;
    fallback_status_setter = None;
    status_tries = Some Catch_state.default_status_tries;
    max_turns = 60;
    send_in_order = [ 6; 2; 5 ];
    heal_item = true;
    medicines = [];
    heal_reserve = None;
  }

let dex_policy : Catch_state.policy =
  {
    status_setter = None;
    setup = None;
    heavy_chipper = None;
    false_swiper = None;
    wall = None;
    ball_name = "Ultra Ball";
    fallback_ball = None;
    first_ball_on_other_status = None;
    max_balls = 20;
    foe_hp_target = 0.15;
    foe_hp_rechip = 0.35;
    reapply_status = false;
    fallback_status_setter = None;
    status_tries = Some Catch_state.default_status_tries;
    max_turns = 30;
    send_in_order = [ 2; 3 ];
    heal_item = true;
    medicines = [];
    heal_reserve = None;
  }

let menu ?(fainted = []) ~active_slot ~active_hp ~foe_hp ~foe_status () =
  Catch_runner.Action_menu
    {
      turn = 0;
      active_slot;
      active_hp_ratio = active_hp;
      foe_hp_ratio = foe_hp;
      foe_status;
      balls_thrown = 0;
      fainted;
      setup_uses_done = 0;
      wall_move_heals_done = 0;
      status_uses_done = 0;
      status_misses = 0;
      fallback_status_uses_done = 0;
      fallback_status_misses = 0;
      medicines_left = [];
      moves_out = [];
    }

let full_menu ~active_slot ~active_hp ~foe_hp ~foe_status =
  menu ~active_slot ~active_hp:(Some active_hp) ~foe_hp:(Some foe_hp)
    ~foe_status:(Some foe_status) ()

let test_kyogre_full_flow _ =
  let events =
    [
      full_menu ~active_slot:1 ~active_hp:1.0 ~foe_hp:1.0 ~foe_status:Healthy;
      full_menu ~active_slot:2 ~active_hp:0.9 ~foe_hp:1.0 ~foe_status:Healthy;
      full_menu ~active_slot:2 ~active_hp:0.9 ~foe_hp:1.0 ~foe_status:Asleep;
      full_menu ~active_slot:5 ~active_hp:0.85 ~foe_hp:1.0 ~foe_status:Asleep;
      full_menu ~active_slot:5 ~active_hp:0.85 ~foe_hp:0.05 ~foe_status:Asleep;
      full_menu ~active_slot:3 ~active_hp:0.90 ~foe_hp:0.05 ~foe_status:Asleep;
      full_menu ~active_slot:3 ~active_hp:0.75 ~foe_hp:0.20 ~foe_status:Healthy;
      full_menu ~active_slot:2 ~active_hp:0.80 ~foe_hp:0.25 ~foe_status:Healthy;
      full_menu ~active_slot:2 ~active_hp:0.80 ~foe_hp:0.40 ~foe_status:Asleep;
      full_menu ~active_slot:5 ~active_hp:0.80 ~foe_hp:0.40 ~foe_status:Asleep;
      full_menu ~active_slot:5 ~active_hp:0.80 ~foe_hp:0.05 ~foe_status:Asleep;
      full_menu ~active_slot:3 ~active_hp:0.30 ~foe_hp:0.05 ~foe_status:Asleep;
      full_menu ~active_slot:3 ~active_hp:0.80 ~foe_hp:0.05 ~foe_status:Asleep;
      Catch_runner.Caught;
    ]
  in
  let steps, recorded = fake_game_steps events in
  let expected_summary : Catch_runner.summary =
    { turns = 13; balls_thrown = 2; switches = 6; heals = 1 }
  in
  assert_that
    (Catch_runner.run steps kyogre_policy)
    (is_outcome ~msg:"kyogre outcome" (Catch_runner.Caught expected_summary));
  assert_that (recorded ())
    (are_actions ~msg:"kyogre actions"
       [
         Cmd (Switch_to 2);
         Cmd (Use_move 1);
         Cmd (Switch_to 5);
         Cmd (Use_move 2);
         Cmd (Switch_to 3);
         Cmd (Throw_ball "Luxury Ball");
         Cmd (Switch_to 2);
         Cmd (Use_move 1);
         Cmd (Switch_to 5);
         Cmd (Use_move 2);
         Cmd (Switch_to 3);
         Cmd (Use_move 4);
         Cmd (Throw_ball "Luxury Ball");
       ])

let test_groudon_rest_and_forced_switch _ =
  let events =
    [
      Catch_runner.Forced_switch { fainted_slot = 2 };
      full_menu ~active_slot:6 ~active_hp:0.95 ~foe_hp:0.05 ~foe_status:Asleep;
      full_menu ~active_slot:6 ~active_hp:0.95 ~foe_hp:1.0 ~foe_status:Asleep;
      full_menu ~active_slot:5 ~active_hp:0.90 ~foe_hp:1.0 ~foe_status:Asleep;
      full_menu ~active_slot:5 ~active_hp:0.90 ~foe_hp:0.05 ~foe_status:Asleep;
      full_menu ~active_slot:6 ~active_hp:0.25 ~foe_hp:0.05 ~foe_status:Asleep;
      full_menu ~active_slot:6 ~active_hp:0.90 ~foe_hp:0.05 ~foe_status:Asleep;
      Catch_runner.Caught;
    ]
  in
  let steps, recorded = fake_game_steps events in
  let expected_summary : Catch_runner.summary =
    { turns = 6; balls_thrown = 2; switches = 3; heals = 1 }
  in
  assert_that
    (Catch_runner.run steps groudon_policy)
    (is_outcome ~msg:"groudon outcome" (Catch_runner.Caught expected_summary));
  assert_that (recorded ())
    (are_actions ~msg:"groudon actions"
       [
         Send_in 6;
         Cmd (Throw_ball "Luxury Ball");
         Cmd (Switch_to 5);
         Cmd (Use_move 2);
         Cmd (Switch_to 6);
         Cmd Heal_active;
         Cmd (Throw_ball "Luxury Ball");
       ])

let test_dex_throw_only _ =
  let blind_menu =
    menu ~active_slot:1 ~active_hp:None ~foe_hp:None ~foe_status:None ()
  in
  let events = [ blind_menu; blind_menu; blind_menu; Catch_runner.Caught ] in
  let steps, recorded = fake_game_steps events in
  assert_that
    (Catch_runner.run steps dex_policy)
    (is_outcome ~msg:"dex outcome"
       (Catch_runner.Caught
          { turns = 3; balls_thrown = 3; switches = 0; heals = 0 }));
  assert_that (recorded ())
    (are_actions ~msg:"dex actions"
       [
         Cmd (Throw_ball "Ultra Ball");
         Cmd (Throw_ball "Ultra Ball");
         Cmd (Throw_ball "Ultra Ball");
       ])

let test_mid_battle_fainted_roles _ =
  (* Sleeper (2) faints; foe wakes up already chipped -> throws, never switches to 2. *)
  let s1, r1 =
    fake_game_steps
      [
        Catch_runner.Forced_switch { fainted_slot = 2 };
        full_menu ~active_slot:3 ~active_hp:0.9 ~foe_hp:0.05 ~foe_status:Healthy;
        Catch_runner.Caught;
      ]
  in
  assert_that
    (Catch_runner.run s1 kyogre_policy)
    (is_outcome ~msg:"fainted sleeper chipped"
       (Catch_runner.Caught
          { turns = 1; balls_thrown = 1; switches = 1; heals = 0 }));
  assert_that (r1 ())
    (are_actions ~msg:"fainted sleeper chipped actions"
       [ Send_in 3; Cmd (Throw_ball "Luxury Ball") ]);
  (* Sleeper (2) faints; foe awake & unchipped with require_status -> pauses cleanly. *)
  let s2, r2 =
    fake_game_steps
      [
        Catch_runner.Forced_switch { fainted_slot = 2 };
        full_menu ~active_slot:3 ~active_hp:0.9 ~foe_hp:1.0 ~foe_status:Healthy;
      ]
  in
  assert_that
    (Catch_runner.run s2 kyogre_policy)
    (is_outcome ~msg:"fainted sleeper unchipped"
       (Catch_runner.Paused
          {
            reason = "need status before false swipe";
            summary = { turns = 0; balls_thrown = 0; switches = 1; heals = 0 };
          }));
  assert_that (r2 ())
    (are_actions ~msg:"fainted sleeper unchipped actions" [ Send_in 3 ]);
  (* False Swiper (5) faints; foe unchipped & paralyzed -> skips chip, throws ball. *)
  let s3, r3 =
    fake_game_steps
      [
        Catch_runner.Forced_switch { fainted_slot = 5 };
        full_menu ~active_slot:3 ~active_hp:0.9 ~foe_hp:1.0
          ~foe_status:Paralyzed;
        Catch_runner.Caught;
      ]
  in
  assert_that
    (Catch_runner.run s3 kyogre_policy)
    (is_outcome ~msg:"fainted swiper at full HP pauses"
       (Catch_runner.Paused
          {
            reason = "foe above HP target and false swiper fainted";
            summary = { turns = 0; balls_thrown = 0; switches = 1; heals = 0 };
          }));
  assert_that (r3 ()) (are_actions ~msg:"fainted swiper actions" [ Send_in 3 ]);
  (* Console A, 2026-11-29: False Swiper (5) faints with the foe paralysed
     and in the red, above the HP target -> throws instead of pausing. *)
  let s3r, r3r =
    fake_game_steps
      [
        Catch_runner.Forced_switch { fainted_slot = 5 };
        full_menu ~active_slot:3 ~active_hp:0.9 ~foe_hp:0.2
          ~foe_status:Paralyzed;
        Catch_runner.Caught;
      ]
  in
  assert_that
    (Catch_runner.run s3r kyogre_policy)
    (is_outcome ~msg:"fainted swiper, paralysed foe in the red"
       (Catch_runner.Caught
          { turns = 1; balls_thrown = 1; switches = 1; heals = 0 }));
  assert_that (r3r ())
    (are_actions ~msg:"fainted swiper, foe in the red actions"
       [ Send_in 3; Cmd (Throw_ball "Luxury Ball") ]);
  (* The same foe in the red but without a status still pauses. *)
  let s3h, _ =
    fake_game_steps
      [
        Catch_runner.Forced_switch { fainted_slot = 5 };
        full_menu ~active_slot:3 ~active_hp:0.9 ~foe_hp:0.2 ~foe_status:Healthy;
      ]
  in
  assert_that
    (Catch_runner.run s3h kyogre_policy)
    (is_outcome ~msg:"fainted swiper, healthy foe in the red"
       (Catch_runner.Paused
          {
            reason = "foe above HP target and false swiper fainted";
            summary = { turns = 0; balls_thrown = 0; switches = 1; heals = 0 };
          }));
  (* Wall (3) faints; active False Swiper (5) low HP -> heals in place, then stays & throws. *)
  let s4, r4 =
    fake_game_steps
      [
        Catch_runner.Forced_switch { fainted_slot = 3 };
        full_menu ~active_slot:5 ~active_hp:0.2 ~foe_hp:0.05 ~foe_status:Asleep;
        full_menu ~active_slot:5 ~active_hp:0.9 ~foe_hp:0.05 ~foe_status:Asleep;
        Catch_runner.Caught;
      ]
  in
  assert_that
    (Catch_runner.run s4 kyogre_policy)
    (is_outcome ~msg:"fainted wall"
       (Catch_runner.Caught
          { turns = 2; balls_thrown = 1; switches = 1; heals = 1 }));
  assert_that (r4 ())
    (are_actions ~msg:"fainted wall actions"
       [ Send_in 2; Cmd Heal_active; Cmd (Throw_ball "Luxury Ball") ])

let test_terminal_no_balls_and_foe_ended _ =
  let blind =
    menu ~active_slot:1 ~active_hp:None ~foe_hp:None ~foe_status:None ()
  in
  let s1, _ = fake_game_steps [ blind; Catch_runner.No_balls ] in
  assert_that
    (Catch_runner.run s1 dex_policy)
    (is_outcome ~msg:"no balls outcome"
       (Catch_runner.No_balls
          { turns = 1; balls_thrown = 1; switches = 0; heals = 0 }));
  let s2, _ = fake_game_steps [ blind; blind; Catch_runner.Foe_ended ] in
  assert_that
    (Catch_runner.run s2 dex_policy)
    (is_outcome ~msg:"foe ended outcome"
       (Catch_runner.Foe_ended
          { turns = 2; balls_thrown = 2; switches = 0; heals = 0 }));
  let s3, _ = fake_game_steps [ blind; Catch_runner.Foe_fainted ] in
  assert_that
    (Catch_runner.run s3 dex_policy)
    (is_outcome ~msg:"foe fainted after a ball: not caught"
       (Catch_runner.Foe_fainted
          { turns = 1; balls_thrown = 1; switches = 0; heals = 0 }))

let test_limits_and_unexpected _ =
  let m =
    full_menu ~active_slot:6 ~active_hp:1.0 ~foe_hp:0.05 ~foe_status:Asleep
  in
  let ball_steps, ball_rec = fake_game_steps [ m; m; m; m ] in
  assert_that
    (Catch_runner.run ball_steps groudon_policy)
    (is_outcome ~msg:"max_balls pause"
       (Catch_runner.Paused
          {
            reason = "ball limit reached (3)";
            summary = { turns = 3; balls_thrown = 3; switches = 0; heals = 0 };
          }));
  assert_that (ball_rec ()) (size_is 3);
  let turn_policy = { dex_policy with max_turns = 2; max_balls = 10 } in
  let blind =
    menu ~active_slot:1 ~active_hp:None ~foe_hp:None ~foe_status:None ()
  in
  let turn_steps, turn_rec = fake_game_steps [ blind; blind; blind ] in
  assert_that
    (Catch_runner.run turn_steps turn_policy)
    (is_outcome ~msg:"max_turns pause"
       (Catch_runner.Paused
          {
            reason = "turn limit reached (2)";
            summary = { turns = 2; balls_thrown = 2; switches = 0; heals = 0 };
          }));
  assert_that (turn_rec ()) (size_is 2);
  let unexp_steps, unexp_rec =
    fake_game_steps [ Catch_runner.Unexpected "unknown dialog prompt" ]
  in
  assert_that
    (Catch_runner.run unexp_steps groudon_policy)
    (is_outcome ~msg:"unexpected pause"
       (Catch_runner.Paused
          {
            reason = "unknown dialog prompt";
            summary = Catch_runner.empty_summary;
          }));
  assert_that (unexp_rec ()) (are_actions ~msg:"unexpected no commands" []);
  let faint_steps, _ =
    fake_game_steps
      [
        Catch_runner.Forced_switch { fainted_slot = 6 };
        Catch_runner.Forced_switch { fainted_slot = 2 };
        Catch_runner.Forced_switch { fainted_slot = 5 };
      ]
  in
  assert_that
    (Catch_runner.run faint_steps groudon_policy)
    (is_outcome ~msg:"no send-in pause"
       (Catch_runner.Paused
          {
            reason = "no healthy send-in left";
            summary = { turns = 0; balls_thrown = 0; switches = 2; heals = 0 };
          }))

let test_lead_tank_chip_then_false_swipe_and_balls _ =
  let policy : Catch_state.policy =
    {
      status_setter = Some { slot = 1; move_slot = 3; hp_floor = 0.35 };
      setup = None;
      heavy_chipper =
        Some
          {
            slot = 5;
            move_slot = 1;
            hp_floor = 0.40;
            foe_hp_floor = 0.30;
            require_status = true;
          };
      false_swiper =
        Some { slot = 1; move_slot = 2; require_status = true; hp_floor = 0.35 };
      wall = Some { slot = 6; heal_move_slot = None; hp_floor = 0.40 };
      ball_name = "Luxury Ball";
      fallback_ball = None;
      first_ball_on_other_status = None;
      max_balls = 50;
      foe_hp_target = 0.15;
      foe_hp_rechip = 0.35;
      reapply_status = true;
      fallback_status_setter = None;
      status_tries = Some Catch_state.default_status_tries;
      max_turns = 60;
      send_in_order = [ 6; 1; 5 ];
      heal_item = true;
      medicines = [];
      heal_reserve = None;
    }
  in
  let events =
    [
      menu ~active_slot:1 ~active_hp:(Some 1.0) ~foe_hp:(Some 1.0)
        ~foe_status:(Some Catch_state.Healthy) ();
      menu ~active_slot:1 ~active_hp:(Some 1.0) ~foe_hp:(Some 1.0)
        ~foe_status:(Some Catch_state.Asleep) ();
      menu ~active_slot:5 ~active_hp:(Some 1.0) ~foe_hp:(Some 1.0)
        ~foe_status:(Some Catch_state.Asleep) ();
      menu ~active_slot:5 ~active_hp:(Some 1.0) ~foe_hp:(Some 0.65)
        ~foe_status:(Some Catch_state.Asleep) ();
      menu ~active_slot:5 ~active_hp:(Some 1.0) ~foe_hp:(Some 0.30)
        ~foe_status:(Some Catch_state.Asleep) ();
      menu ~active_slot:1 ~active_hp:(Some 1.0) ~foe_hp:(Some 0.30)
        ~foe_status:(Some Catch_state.Asleep) ();
      menu ~active_slot:1 ~active_hp:(Some 1.0) ~foe_hp:(Some 0.10)
        ~foe_status:(Some Catch_state.Asleep) ();
      menu ~active_slot:6 ~active_hp:(Some 1.0) ~foe_hp:(Some 0.10)
        ~foe_status:(Some Catch_state.Asleep) ();
      Catch_runner.Caught;
    ]
  in
  let steps, record = fake_game_steps events in
  let outcome = Catch_runner.run steps policy in
  assert_that outcome
    (is_outcome ~msg:"lead + tank + false_swipe caught"
       (Catch_runner.Caught
          { turns = 8; balls_thrown = 1; switches = 3; heals = 0 }));
  assert_that (record ())
    (are_actions ~msg:"lead + tank + false_swipe trace"
       [
         Cmd (Catch_state.Use_move 3);
         Cmd (Catch_state.Switch_to 5);
         Cmd (Catch_state.Use_move 1);
         Cmd (Catch_state.Use_move 1);
         Cmd (Catch_state.Switch_to 1);
         Cmd (Catch_state.Use_move 2);
         Cmd (Catch_state.Switch_to 6);
         Cmd (Catch_state.Throw_ball "Luxury Ball");
       ])

let test_regression_fainted_swiper_and_status_pp _ =
  (* Regression from Console A battle-catch-testing-3 (T54-T56):
     1. When solo Venusaur (status + false swiper + wall) faints and Groudon
        uses Rest back to 100% HP, the policy must pause instead of throwing
        Luxury Balls at full HP.
     2. When Sleep Powder hits 0 PP (15 uses) and foe is already at 10% HP,
        the policy stops clicking move 3 and throws balls directly. *)
  let venusaur_policy : Catch_state.policy =
    {
      status_setter = Some { slot = 1; move_slot = 3; hp_floor = 0.55 };
      setup = Some { slot = 1; move_slot = 4; uses = 2; require_status = true };
      heavy_chipper = None;
      false_swiper =
        Some { slot = 1; move_slot = 2; require_status = true; hp_floor = 0.55 };
      wall = Some { slot = 1; heal_move_slot = Some 1; hp_floor = 0.55 };
      ball_name = "Luxury Ball";
      fallback_ball = None;
      first_ball_on_other_status = None;
      max_balls = 60;
      foe_hp_target = 0.15;
      foe_hp_rechip = 0.35;
      reapply_status = true;
      fallback_status_setter = None;
      status_tries = Some Catch_state.default_status_tries;
      max_turns = 80;
      send_in_order = [ 1; 2; 3 ];
      heal_item = true;
      medicines = [];
      heal_reserve = None;
    }
  in
  let events_rest_after_faint =
    [
      Catch_runner.Forced_switch { fainted_slot = 1 };
      full_menu ~active_slot:2 ~active_hp:1.0 ~foe_hp:1.0
        ~foe_status:Catch_state.Asleep;
    ]
  in
  let steps1, record1 = fake_game_steps events_rest_after_faint in
  let out1 = Catch_runner.run steps1 venusaur_policy in
  assert_that out1
    (matching
       ~msg:"expected Paused when false swiper fainted and foe at 100% HP"
       (function
         | Catch_runner.Paused { summary; _ } -> Some summary | _ -> None)
       (match_summary ~turns:__
          ~balls_thrown:
            (equal_to ~printer:string_of_int ~msg:"no balls thrown at full HP" 0)
          ~switches:__ ~heals:__));
  assert_that (record1 ())
    (are_actions ~msg:"forced switch to slot 2 then paused" [ Send_in 2 ]);
  let pp_exhausted_state : Catch_state.t =
    {
      turn = 20;
      active_slot = 1;
      active_hp_ratio = Some 0.9;
      foe_hp_ratio = Some 0.10;
      foe_status = Some Catch_state.Healthy;
      balls_thrown = 5;
      fainted = [];
      setup_uses_done = 2;
      wall_move_heals_done = 5;
      status_uses_done = 15;
      status_misses = 0;
      fallback_status_uses_done = 0;
      fallback_status_misses = 0;
      medicines_left = [];
      moves_out = [];
    }
  in
  assert_that
    (Catch_policy.decide venusaur_policy pp_exhausted_state)
    (is_command ~msg:"status 0 PP throws ball at 10% HP"
       (Catch_state.Throw_ball "Luxury Ball"));
  let low_hp_after_5_heals =
    { pp_exhausted_state with active_hp_ratio = Some 0.40 }
  in
  assert_that
    (Catch_policy.decide venusaur_policy low_hp_after_5_heals)
    (is_command ~msg:"wall heal 0 PP falls back to Heal_active"
       Catch_state.Heal_active);
  let fallback_policy =
    { venusaur_policy with fallback_ball = Some (25, "Dusk Ball") }
  in
  let late_turn_state = { pp_exhausted_state with turn = 25 } in
  assert_that
    (Catch_policy.decide fallback_policy late_turn_state)
    (is_command ~msg:"turn >= 25 switches to fallback Dusk Ball"
       (Catch_state.Throw_ball "Dusk Ball"))

(* A Stun Spore catcher (FRLG console B's Parasect: status and False Swipe on
   one Pokémon): once the foe reads Paralyzed it counts as statused, so the
   loop never casts again and False Swipe goes ahead, as with Sleep. *)
let test_paralysis_counts_as_status _ =
  let one_mon_policy : Catch_state.policy =
    {
      dex_policy with
      status_setter = Some { slot = 1; move_slot = 1; hp_floor = 0.35 };
      false_swiper =
        Some { slot = 1; move_slot = 2; require_status = true; hp_floor = 0.35 };
      reapply_status = true;
    }
  in
  let events =
    [
      full_menu ~active_slot:1 ~active_hp:1.0 ~foe_hp:1.0 ~foe_status:Healthy;
      full_menu ~active_slot:1 ~active_hp:1.0 ~foe_hp:1.0 ~foe_status:Paralyzed;
      full_menu ~active_slot:1 ~active_hp:1.0 ~foe_hp:0.5 ~foe_status:Paralyzed;
      full_menu ~active_slot:1 ~active_hp:1.0 ~foe_hp:0.05 ~foe_status:Paralyzed;
      Catch_runner.Caught;
    ]
  in
  let steps, recorded = fake_game_steps events in
  assert_that
    (Catch_runner.run steps one_mon_policy)
    (is_outcome ~msg:"paralysis outcome"
       (Catch_runner.Caught
          { turns = 4; balls_thrown = 1; switches = 0; heals = 0 }));
  assert_that (recorded ())
    (are_actions ~msg:"Stun Spore once, then False Swipe and a ball"
       [
         Cmd (Use_move 1);
         Cmd (Use_move 2);
         Cmd (Use_move 2);
         Cmd (Throw_ball "Ultra Ball");
       ]);
  let other_status : Catch_state.t =
    {
      turn = 1;
      active_slot = 1;
      active_hp_ratio = Some 1.0;
      foe_hp_ratio = Some 1.0;
      foe_status = Some Catch_state.Other_status;
      balls_thrown = 0;
      fainted = [];
      setup_uses_done = 0;
      wall_move_heals_done = 0;
      status_uses_done = 1;
      status_misses = 0;
      fallback_status_uses_done = 0;
      fallback_status_misses = 0;
      medicines_left = [];
      moves_out = [];
    }
  in
  assert_that
    (Catch_policy.decide one_mon_policy other_status)
    (is_command ~msg:"any other status also lets False Swipe go ahead"
       (Use_move 2))

(* Console A, 2026-11-29 (battle-catch-testing-2 to -4): Latias's Reflect
   Type copied Electrode's Electric type, so Thunder Wave had no effect and
   the catcher used it for 15 turns. Two status turns in a row that leave the
   foe without a status give that move up: with a fallback status user it
   comes next, and once both are given up the catcher pauses. *)
let reflect_type_policy : Catch_state.policy =
  {
    dex_policy with
    status_setter = Some { slot = 1; move_slot = 2; hp_floor = 0.35 };
    false_swiper =
      Some { slot = 2; move_slot = 2; require_status = true; hp_floor = 0.35 };
    reapply_status = true;
    status_tries = Some Catch_state.default_status_tries;
  }

let unstatused ~active_slot =
  full_menu ~active_slot ~active_hp:1.0 ~foe_hp:1.0 ~foe_status:Healthy

let no_effect_reason =
  "status move has no effect on the foe after 2 tries in a row"

let test_immune_foe_pauses _ =
  let events =
    [
      unstatused ~active_slot:1;
      unstatused ~active_slot:1;
      unstatused ~active_slot:1;
    ]
  in
  let steps, recorded = fake_game_steps events in
  assert_that
    (Catch_runner.run steps reflect_type_policy)
    (is_outcome ~msg:"pauses once Thunder Wave is given up"
       (Catch_runner.Paused
          {
            reason = no_effect_reason;
            summary = { turns = 2; balls_thrown = 0; switches = 0; heals = 0 };
          }));
  assert_that (recorded ())
    (are_actions ~msg:"Thunder Wave twice, then no more"
       [ Cmd (Use_move 2); Cmd (Use_move 2) ])

let test_immune_foe_second_status _ =
  let policy =
    {
      reflect_type_policy with
      fallback_status_setter = Some { slot = 2; move_slot = 3; hp_floor = 0.35 };
    }
  in
  let events =
    [
      (* A miss, then paralysis lands and is later cured: one more miss
         leaves Thunder Wave in use, as the landed status reset the count. *)
      unstatused ~active_slot:1;
      unstatused ~active_slot:1;
      full_menu ~active_slot:1 ~active_hp:1.0 ~foe_hp:1.0 ~foe_status:Paralyzed;
      unstatused ~active_slot:2;
      unstatused ~active_slot:1;
      unstatused ~active_slot:1;
    ]
  in
  let steps, recorded = fake_game_steps events in
  ignore (Catch_runner.run steps policy : Catch_runner.outcome);
  assert_that (recorded ())
    (are_actions ~msg:"a landed status resets the misses"
       [
         Cmd (Use_move 2);
         Cmd (Use_move 2);
         Cmd (Switch_to 2);
         Cmd (Switch_to 1);
         Cmd (Use_move 2);
         Cmd (Use_move 2);
       ]);
  let events =
    [
      unstatused ~active_slot:1;
      unstatused ~active_slot:1;
      unstatused ~active_slot:1;
      unstatused ~active_slot:2;
      full_menu ~active_slot:2 ~active_hp:1.0 ~foe_hp:1.0 ~foe_status:Asleep;
      full_menu ~active_slot:2 ~active_hp:1.0 ~foe_hp:0.05 ~foe_status:Asleep;
      Catch_runner.Caught;
    ]
  in
  let steps, recorded = fake_game_steps events in
  assert_that
    (Catch_runner.run steps policy)
    (is_outcome ~msg:"Sleep Powder lands after Thunder Wave is given up"
       (Catch_runner.Caught
          { turns = 6; balls_thrown = 1; switches = 1; heals = 0 }));
  assert_that (recorded ())
    (are_actions ~msg:"Thunder Wave twice, then Venusaur's Sleep Powder"
       [
         Cmd (Use_move 2);
         Cmd (Use_move 2);
         Cmd (Switch_to 2);
         Cmd (Use_move 3);
         Cmd (Use_move 2);
         Cmd (Throw_ball "Ultra Ball");
       ]);
  let events =
    [
      unstatused ~active_slot:1;
      unstatused ~active_slot:1;
      unstatused ~active_slot:1;
      unstatused ~active_slot:2;
      unstatused ~active_slot:2;
      unstatused ~active_slot:2;
    ]
  in
  let steps, recorded = fake_game_steps events in
  assert_that
    (Catch_runner.run steps policy)
    (is_outcome ~msg:"pauses once both status moves are given up"
       (Catch_runner.Paused
          {
            reason = no_effect_reason;
            summary = { turns = 5; balls_thrown = 0; switches = 1; heals = 0 };
          }));
  assert_that (recorded ())
    (are_actions ~msg:"each status move twice"
       [
         Cmd (Use_move 2);
         Cmd (Use_move 2);
         Cmd (Switch_to 2);
         Cmd (Use_move 3);
         Cmd (Use_move 3);
       ])

(* The user, 2026-11-30: a shiny Latios took 35 turns, 18 balls and 11
   heals. Once balls are due (the foe statused and at its HP target), heals
   wait while more than [heal_reserve] party members can still fight. *)
let reserve_policy reserve =
  {
    kyogre_policy with
    send_in_order = [ 3; 2; 5; 1; 4; 6 ];
    medicines = [ "Full Restore" ];
    heal_reserve = reserve;
  }

let hurt_state ~active_slot ~foe_hp ~fainted ~medicines : Catch_state.t =
  {
    turn = 10;
    active_slot;
    active_hp_ratio = Some 0.30;
    foe_hp_ratio = Some foe_hp;
    foe_status = Some Catch_state.Asleep;
    balls_thrown = 3;
    fainted;
    setup_uses_done = 0;
    wall_move_heals_done = 0;
    status_uses_done = 1;
    status_misses = 0;
    fallback_status_uses_done = 0;
    fallback_status_misses = 0;
    medicines_left = (if medicines then [ ("Full Restore", 1) ] else []);
    moves_out = [];
  }

let test_heal_reserve _ =
  let five_left = [ 6 ] and two_left = [ 6; 1; 4; 5 ] in
  let wall_hurt ?(medicines = true) fainted =
    hurt_state ~active_slot:3 ~foe_hp:0.05 ~fainted ~medicines
  in
  let decide reserve state =
    Catch_policy.decide (reserve_policy reserve) state
  in
  assert_that
    (decide (Some 2) (wall_hurt five_left))
    (is_command ~msg:"ball phase, five left: a ball, not a heal"
       (Throw_ball "Luxury Ball"));
  assert_that
    (decide (Some 2) (wall_hurt ~medicines:false five_left))
    (is_command ~msg:"ball phase, five left: no wall heal move either"
       (Throw_ball "Luxury Ball"));
  assert_that
    (decide (Some 2) (wall_hurt two_left))
    (is_command ~msg:"ball phase, two left: medicine as before"
       (Use_medicine "Full Restore"));
  assert_that
    (decide (Some 2) (wall_hurt ~medicines:false two_left))
    (is_command ~msg:"ball phase, two left: wall heal move as before"
       (Use_move 4));
  assert_that
    (decide (Some 0) (wall_hurt two_left))
    (is_command ~msg:"reserve 0: no heal with two left"
       (Throw_ball "Luxury Ball"));
  (* The foe healthy again: the status setter is due, so it is not the ball
     phase, and the hurt wall heals. *)
  assert_that
    (decide (Some 2)
       { (wall_hurt five_left) with foe_status = Some Catch_state.Healthy })
    (is_command ~msg:"foe unstatused: medicine as before"
       (Use_medicine "Full Restore"));
  (* Before the ball phase the False Swiper at 30% heals, or retreats to the
     wall with no medicine left. *)
  let swiper_hurt medicines =
    hurt_state ~active_slot:5 ~foe_hp:1.0 ~fainted:five_left ~medicines
  in
  assert_that
    (decide (Some 2) (swiper_hurt true))
    (is_command ~msg:"before the ball phase: medicine as before"
       (Use_medicine "Full Restore"));
  assert_that
    (decide (Some 2) (swiper_hurt false))
    (is_command ~msg:"before the ball phase: retreat to the wall as before"
       (Switch_to 3));
  assert_that
    (decide None (wall_hurt five_left))
    (is_command ~msg:"None: medicine as before" (Use_medicine "Full Restore"));
  assert_that
    (decide None (wall_hurt ~medicines:false five_left))
    (is_command ~msg:"None: wall heal move as before" (Use_move 4))

(* The wall and False Swiper faint once balls are due: each replacement comes
   from send_in_order, skipping the fainted, and throws without healing. *)
let test_held_heals_send_in_order _ =
  let events =
    [
      full_menu ~active_slot:3 ~active_hp:0.30 ~foe_hp:0.05 ~foe_status:Asleep;
      Catch_runner.Forced_switch { fainted_slot = 3 };
      full_menu ~active_slot:2 ~active_hp:0.30 ~foe_hp:0.05 ~foe_status:Asleep;
      Catch_runner.Forced_switch { fainted_slot = 2 };
      full_menu ~active_slot:5 ~active_hp:0.9 ~foe_hp:0.05 ~foe_status:Asleep;
      Catch_runner.Caught;
    ]
  in
  let steps, recorded = fake_game_steps events in
  assert_that
    (Catch_runner.run steps (reserve_policy (Some 2)))
    (is_outcome ~msg:"held heals outcome"
       (Catch_runner.Caught
          { turns = 3; balls_thrown = 3; switches = 2; heals = 0 }));
  assert_that (recorded ())
    (are_actions ~msg:"balls, and send-ins in order"
       [
         Cmd (Throw_ball "Luxury Ball");
         Send_in 2;
         Cmd (Throw_ball "Luxury Ball");
         Send_in 5;
         Cmd (Throw_ball "Luxury Ball");
       ])

(* FRLG's Phase 1 on console B, 2026-11-30: Spore from slot 1, False Swipe
   from slot 2, no wall and no heal item. A shiny Articuno at 1 HP woke, froze
   Parasect, and the catch opened the Items pocket for a heal there was none
   of: the run failed and the shiny was lost. *)
let phase1_policy : Catch_state.policy =
  {
    dex_policy with
    status_setter = Some { slot = 1; move_slot = 1; hp_floor = 0.35 };
    false_swiper =
      Some { slot = 2; move_slot = 1; require_status = true; hp_floor = 0.35 };
    ball_name = "Luxury Ball";
    max_balls = 99;
    max_turns = 80;
    reapply_status = true;
    status_tries = None;
    send_in_order = [ 1; 2 ];
    heal_item = false;
  }

let low_foe ?(status_misses = 0) ~active_hp foe_status : Catch_state.t =
  {
    (hurt_state ~active_slot:1 ~foe_hp:0.01 ~fainted:[] ~medicines:false) with
    active_hp_ratio = Some active_hp;
    foe_status = Some foe_status;
    status_misses;
  }

let test_target_kept_by_balls _ =
  let decide = Catch_policy.decide phase1_policy in
  let ball = Catch_state.Throw_ball "Luxury Ball" in
  assert_that
    (decide (low_foe ~active_hp:0.1 Asleep))
    (is_command ~msg:"below its floor, no heal item: a ball" ball);
  assert_that
    (Catch_policy.decide
       { phase1_policy with heal_item = true }
       (low_foe ~active_hp:0.1 Asleep))
    (is_command ~msg:"below its floor with a heal item: the heal"
       Catch_state.Heal_active);
  assert_that
    (decide (low_foe ~active_hp:0.9 Healthy))
    (is_command ~msg:"awake at 1 HP: Spore first" (Catch_state.Use_move 1));
  assert_that
    (decide (low_foe ~status_misses:1 ~active_hp:0.1 Healthy))
    (is_command ~msg:"awake at 1 HP after a Spore that failed: a ball" ball);
  assert_that
    (Catch_policy.decide
       { phase1_policy with status_tries = Some 1 }
       (low_foe ~status_misses:1 ~active_hp:0.9 Healthy))
    (is_command ~msg:"status given up at 1 HP: a ball, not a pause" ball)

(* The incident's turns: Spore from a frozen Parasect leaves Articuno awake;
   the next turn throws instead of Spore again or a heal. *)
let test_frozen_sleeper_throws _ =
  let events =
    [
      full_menu ~active_slot:1 ~active_hp:0.1 ~foe_hp:0.01 ~foe_status:Healthy;
      full_menu ~active_slot:1 ~active_hp:0.1 ~foe_hp:0.01 ~foe_status:Healthy;
      Catch_runner.Caught;
    ]
  in
  let steps, recorded = fake_game_steps events in
  assert_that
    (Catch_runner.run steps phase1_policy)
    (is_outcome ~msg:"caught"
       (Catch_runner.Caught
          { turns = 2; balls_thrown = 1; switches = 0; heals = 0 }));
  assert_that (recorded ())
    (are_actions ~msg:"Spore, then a ball"
       [ Cmd (Use_move 1); Cmd (Throw_ball "Luxury Ball") ])

(* A shiny poisoned before Spore lands throws the best ball first, ahead of
   chipping or setup, then goes on as before if it breaks free. *)
let test_poisoned_shiny_throws_best_ball_first _ =
  let policy =
    { phase1_policy with first_ball_on_other_status = Some "best-ball" }
  in
  let state ?(balls_thrown = 0) foe_status : Catch_state.t =
    {
      (hurt_state ~active_slot:1 ~foe_hp:0.9 ~fainted:[] ~medicines:false) with
      active_hp_ratio = Some 0.8;
      foe_status = Some foe_status;
      balls_thrown;
    }
  in
  assert_that
    (Catch_policy.decide policy (state Other_status))
    (is_command ~msg:"poisoned at 0 balls: throw best ball first"
       (Catch_state.Throw_ball "best-ball"));
  assert_that
    (Catch_policy.decide policy (state ~balls_thrown:1 Other_status))
    (is_command ~msg:"after first throw: goes on to False Swiper"
       (Catch_state.Switch_to 2));
  assert_that
    (Catch_policy.decide policy (state Healthy))
    (is_command ~msg:"healthy: Spore first" (Catch_state.Use_move 1));
  assert_that
    (Catch_policy.decide policy (state Paralyzed))
    (is_command ~msg:"paralyzed: does not trigger best ball"
       (Catch_state.Switch_to 2))

let () =
  run_test_tt_main
    ("catch"
    >::: [
           "kyogre_full_flow" >:: test_kyogre_full_flow;
           "target kept by balls" >:: test_target_kept_by_balls;
           "frozen sleeper throws" >:: test_frozen_sleeper_throws;
           "poisoned shiny throws best ball first"
           >:: test_poisoned_shiny_throws_best_ball_first;
           "groudon_rest_and_forced_switch"
           >:: test_groudon_rest_and_forced_switch;
           "dex_throw_only" >:: test_dex_throw_only;
           "mid_battle_fainted_roles" >:: test_mid_battle_fainted_roles;
           "terminal_no_balls_and_foe_ended"
           >:: test_terminal_no_balls_and_foe_ended;
           "limits_and_unexpected" >:: test_limits_and_unexpected;
           "lead_tank_chip_then_false_swipe_and_balls"
           >:: test_lead_tank_chip_then_false_swipe_and_balls;
           "regression_fainted_swiper_and_status_pp"
           >:: test_regression_fainted_swiper_and_status_pp;
           "paralysis_counts_as_status" >:: test_paralysis_counts_as_status;
           "immune_foe_pauses" >:: test_immune_foe_pauses;
           "immune_foe_second_status" >:: test_immune_foe_second_status;
           "heal_reserve" >:: test_heal_reserve;
           "held_heals_send_in_order" >:: test_held_heals_send_in_order;
         ])
