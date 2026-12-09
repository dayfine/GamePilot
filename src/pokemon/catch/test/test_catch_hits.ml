(* Unit tests for the hits our members take (Member_hits), the lasting status
   move a status user turns to once it is nearly out, and revives
   (Revive_choice), through Catch_policy.decide and Catch_runner.run with a
   scripted fake of a battle's game_steps. *)

open OUnit2
open Matchers
open Pokemon_catch

type command = Catch_state.command =
  | Use_move of int
  | Switch_to of int
  | Throw_ball of string
  | Heal_active
  | Use_medicine of string
  | Revive of { item : string; slot : int }
  | Pause_for_user of string
[@@deriving show]

type recorded_action = Cmd of command | Send_in of int [@@deriving show]

let is_command = equal_to ~printer:show_command
let are_actions = equal_to ~printer:[%show: recorded_action list]
let is_moves = equal_to ~printer:[%show: int option]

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

(* FRLG console B's pair: Parasect in slot 1 with Spore (move 1) and Stun
   Spore (move 2), Scyther in slot 2 with False Swipe (move 1). *)
let pair_policy : Catch_state.policy =
  {
    status_setter = Some { slot = 1; move_slot = 1; hp_floor = 0.1 };
    fallback_status_setter = None;
    status_tries = None;
    setup = None;
    heavy_chipper = None;
    false_swiper =
      Some { slot = 2; move_slot = 1; require_status = true; hp_floor = 0.1 };
    wall = None;
    ball_name = "Ultra Ball";
    fallback_ball = None;
    max_balls = 60;
    foe_hp_target = 0.15;
    foe_hp_rechip = 0.25;
    reapply_status = true;
    max_turns = 80;
    send_in_order = [ 1; 2 ];
    heal_item = false;
    medicines = [];
    heal_reserve = None;
    lasting_status_move = Some 2;
    revives = [];
  }

let state ?(hp_seen = []) ?(largest_hit = []) ?(fainted = []) ?(revives = 0)
    ~active_slot ~active_hp ~foe_hp foe_status : Catch_state.t =
  {
    (Catch_state.observed ~turn:3 ~active_slot ~active_hp_ratio:(Some active_hp)
       ~foe_hp_ratio:(Some foe_hp) ~foe_status:(Some foe_status) ~balls_thrown:0)
    with
    hp_seen;
    largest_hit;
    fainted;
    medicines_left = [ ("Revive", revives) ];
  }

let menu ?revives ~active_slot ~active_hp ~foe_hp foe_status =
  Catch_runner.Action_menu
    (state ?revives ~active_slot ~active_hp ~foe_hp foe_status)

let test_moves_left _ =
  let s =
    state ~active_slot:1 ~active_hp:0.5 ~foe_hp:1.0 Healthy
      ~hp_seen:[ (2, 0.9); (3, 0.3) ]
      ~largest_hit:[ (1, 0.2); (2, 0.4); (3, 0.4) ]
  in
  assert_that
    (Member_hits.moves_left s 1)
    (is_moves ~msg:"on the field: a move per hit it survives" (Some 3));
  assert_that
    (Member_hits.moves_left s 2)
    (is_moves ~msg:"benched: the switch-in hit comes first" (Some 2));
  assert_that
    (Member_hits.moves_left s 3)
    (is_moves ~msg:"benched below one hit: faints on the switch-in" (Some 0));
  assert_that
    (Member_hits.moves_left s 4)
    (is_moves ~msg:"never seen: unknown, assumed fine" None);
  assert_that
    (Member_hits.moves_left_at s ~slot:2 ~hp:0.5)
    (is_moves ~msg:"revived to half HP" (Some 1))

let test_hits_seen _ =
  let seen = Member_hits.nothing_seen in
  let seen = Member_hits.on_field seen ~slot:1 ~hp:1.0 in
  let seen = Member_hits.on_field seen ~slot:1 ~hp:0.75 in
  let seen = Member_hits.on_field seen ~slot:1 ~hp:0.625 in
  let is_list = equal_to ~printer:[%show: (int * float) list] in
  assert_that seen.largest_hit
    (is_list ~msg:"the largest drop in one turn" [ (1, 0.25) ]);
  let healed = Member_hits.healed seen ~slot:1 in
  let after_heal = Member_hits.on_field healed ~slot:1 ~hp:0.25 in
  assert_that after_heal.largest_hit
    (is_list ~msg:"no drop measured across a heal" [ (1, 0.25) ]);
  let fainted = Member_hits.fainted seen ~slot:1 in
  assert_that fainted.largest_hit
    (is_list ~msg:"a faint counts the HP it had" [ (1, 0.625) ]);
  assert_that (Member_hits.revived fainted ~slot:1 ~hp:0.5).hp_seen
    (is_list ~msg:"a revive sets the HP" [ (1, 0.5) ])

let test_lasting_status_when_nearly_out _ =
  let decide = Catch_policy.decide pair_policy in
  assert_that
    (decide (state ~active_slot:1 ~active_hp:1.0 ~foe_hp:1.0 Healthy))
    (is_command ~msg:"no hit seen yet: Spore" (Use_move 1));
  assert_that
    (decide
       (state ~active_slot:1 ~active_hp:1.0 ~foe_hp:1.0 Healthy
          ~largest_hit:[ (1, 0.2) ]))
    (is_command ~msg:"five moves left: Spore" (Use_move 1));
  assert_that
    (decide
       (state ~active_slot:1 ~active_hp:0.7 ~foe_hp:1.0 Healthy
          ~largest_hit:[ (1, 0.4) ]))
    (is_command ~msg:"two moves left: Stun Spore" (Use_move 2));
  assert_that
    (Catch_policy.decide
       { pair_policy with lasting_status_move = None }
       (state ~active_slot:1 ~active_hp:0.7 ~foe_hp:1.0 Healthy
          ~largest_hit:[ (1, 0.4) ]))
    (is_command ~msg:"no lasting move configured: Spore" (Use_move 1));
  assert_that
    (decide
       {
         (state ~active_slot:1 ~active_hp:0.7 ~foe_hp:1.0 Healthy
            ~largest_hit:[ (1, 0.4) ])
         with
         moves_out = [ (1, 2) ];
       })
    (is_command ~msg:"Stun Spore out of PP: Spore" (Use_move 1))

(* The Moltres catch: Parasect benched at 0.3 HP after a 0.4 hit would faint
   on its switch-in, so it is given up and Scyther swipes the awake foe. *)
let test_status_user_lost_on_switch_in _ =
  let decide = Catch_policy.decide pair_policy in
  assert_that
    (decide
       (state ~active_slot:2 ~active_hp:1.0 ~foe_hp:1.0 Healthy
          ~hp_seen:[ (1, 0.3) ]
          ~largest_hit:[ (1, 0.4) ]))
    (is_command ~msg:"no switch into a sure faint: False Swipe" (Use_move 1));
  assert_that
    (decide
       (state ~active_slot:2 ~active_hp:1.0 ~foe_hp:1.0 Healthy
          ~hp_seen:[ (1, 0.9) ]
          ~largest_hit:[ (1, 0.4) ]))
    (is_command ~msg:"it would survive the switch-in: it goes in" (Switch_to 1))

let test_runner_turns_to_lasting_status _ =
  let events =
    [
      menu ~active_slot:1 ~active_hp:1.0 ~foe_hp:1.0 Healthy;
      menu ~active_slot:1 ~active_hp:0.6 ~foe_hp:1.0 Asleep;
      menu ~active_slot:2 ~active_hp:1.0 ~foe_hp:1.0 Asleep;
      menu ~active_slot:2 ~active_hp:1.0 ~foe_hp:0.5 Healthy;
      menu ~active_slot:1 ~active_hp:0.2 ~foe_hp:0.5 Healthy;
      menu ~active_slot:1 ~active_hp:0.2 ~foe_hp:0.5 Paralyzed;
      Catch_runner.Caught;
    ]
  in
  let steps, recorded = fake_game_steps events in
  ignore (Catch_runner.run steps pair_policy : Catch_runner.outcome);
  assert_that (recorded ())
    (are_actions ~msg:"Spore, then Stun Spore once a 0.4 hit was seen"
       [
         Cmd (Use_move 1);
         Cmd (Switch_to 2);
         Cmd (Use_move 1);
         Cmd (Switch_to 1);
         Cmd (Use_move 2);
         Cmd (Switch_to 2);
       ])

let revive_policy =
  { pair_policy with lasting_status_move = None; revives = [ "Revive" ] }

let test_revive_choice _ =
  let decide = Catch_policy.decide revive_policy in
  let swiper_down ?(revives = 1) ?(largest_hit = []) foe_hp =
    state ~active_slot:1 ~active_hp:1.0 ~foe_hp Asleep ~fainted:[ 2 ] ~revives
      ~largest_hit
  in
  assert_that
    (decide (swiper_down 1.0))
    (is_command ~msg:"False Swiper down, foe HP high: revive it"
       (Revive { item = "Revive"; slot = 2 }));
  assert_that
    (decide (swiper_down 0.1))
    (is_command ~msg:"foe HP low already: a ball" (Throw_ball "Ultra Ball"));
  assert_that
    (decide (swiper_down ~revives:0 1.0))
    (is_command ~msg:"no Revive left: a ball" (Throw_ball "Ultra Ball"));
  assert_that
    (decide (swiper_down ~largest_hit:[ (2, 0.6) ] 1.0))
    (is_command ~msg:"it would faint on the switch-in: a ball"
       (Throw_ball "Ultra Ball"));
  assert_that
    (Catch_policy.decide
       {
         revive_policy with
         fallback_status_setter =
           Some { slot = 3; move_slot = 1; hp_floor = 0.1 };
       }
       (state ~active_slot:2 ~active_hp:1.0 ~foe_hp:1.0 Healthy ~fainted:[ 1 ]
          ~revives:1))
    (is_command ~msg:"another status user left: it goes in" (Switch_to 3))

(* Parasect faints at 0.3 HP; a Revive brings it back to half, it survives
   the 0.3 switch-in hit and puts the foe to sleep again. *)
let test_runner_revives_status_user _ =
  let events =
    [
      menu ~active_slot:1 ~active_hp:0.3 ~foe_hp:1.0 Healthy ~revives:1;
      Catch_runner.Forced_switch { fainted_slot = 1 };
      menu ~active_slot:2 ~active_hp:1.0 ~foe_hp:1.0 Healthy ~revives:1;
      menu ~active_slot:2 ~active_hp:0.9 ~foe_hp:1.0 Healthy ~revives:0;
      menu ~active_slot:1 ~active_hp:0.2 ~foe_hp:1.0 Healthy ~revives:0;
      Catch_runner.Caught;
    ]
  in
  let steps, recorded = fake_game_steps events in
  assert_that
    (Catch_runner.run steps revive_policy)
    (equal_to ~msg:"the revive counts as a heal"
       (Catch_runner.Caught
          { turns = 4; balls_thrown = 0; switches = 2; heals = 1 }));
  assert_that (recorded ())
    (are_actions ~msg:"Spore, faint, Revive, back in, Spore"
       [
         Cmd (Use_move 1);
         Send_in 2;
         Cmd (Revive { item = "Revive"; slot = 1 });
         Cmd (Switch_to 1);
         Cmd (Use_move 1);
       ])

(* Parasect fainted from 0.6 HP: revived to half it would faint again on the
   switch-in, so Scyther swipes on without it. *)
let test_runner_no_revive_into_a_faint _ =
  let events =
    [
      menu ~active_slot:1 ~active_hp:0.6 ~foe_hp:1.0 Healthy ~revives:1;
      Catch_runner.Forced_switch { fainted_slot = 1 };
      menu ~active_slot:2 ~active_hp:1.0 ~foe_hp:1.0 Healthy ~revives:1;
      Catch_runner.Caught;
    ]
  in
  let steps, recorded = fake_game_steps events in
  ignore (Catch_runner.run steps revive_policy : Catch_runner.outcome);
  assert_that (recorded ())
    (are_actions ~msg:"no revive: False Swipe"
       [ Cmd (Use_move 1); Send_in 2; Cmd (Use_move 1) ])

let () =
  run_test_tt_main
    ("catch hits"
    >::: [
           "moves left" >:: test_moves_left;
           "hits seen" >:: test_hits_seen;
           "lasting status when nearly out"
           >:: test_lasting_status_when_nearly_out;
           "status user lost on switch-in"
           >:: test_status_user_lost_on_switch_in;
           "runner turns to lasting status"
           >:: test_runner_turns_to_lasting_status;
           "revive choice" >:: test_revive_choice;
           "runner revives status user" >:: test_runner_revives_status_user;
           "runner no revive into a faint"
           >:: test_runner_no_revive_into_a_faint;
         ])
