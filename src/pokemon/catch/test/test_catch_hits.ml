(* Unit tests for the hits our members take (Member_hits) and the lasting
   status move a status user turns to once it is nearly out, through Catch_policy.decide and Catch_runner.run with a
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
  | Use_battle_item of string
  | Revive of { item : string; slot : int }
  | Run_away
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
    status_cures = [];
    chip_plan = None;
  }

let state ?(hp_seen = []) ?(largest_hit = []) ~active_slot ~active_hp ~foe_hp
    foe_status : Catch_state.t =
  {
    (Catch_state.observed ~turn:3 ~active_slot ~active_hp_ratio:(Some active_hp)
       ~foe_hp_ratio:(Some foe_hp) ~foe_status:(Some foe_status) ~balls_thrown:0)
    with
    hp_seen;
    largest_hit;
  }

let menu ~active_slot ~active_hp ~foe_hp foe_status =
  Catch_runner.Action_menu (state ~active_slot ~active_hp ~foe_hp foe_status)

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
    (is_moves ~msg:"never seen: unknown, assumed fine" None)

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
    (is_list ~msg:"a faint counts the HP it had" [ (1, 0.625) ])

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
         ])
