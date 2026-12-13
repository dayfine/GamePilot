(* Unit tests for reviving a fainted wall or chipper (Catch_state.Revive):
   the shiny Mewtwo catch of 2026-12-12 (static RNG, console). Parasect (slot 1)
   paralyses it with Stun Spore, Haunter (slot 5) is the wall and chips with
   Night Shade. Mewtwo's Psychic knocked Haunter out, Parasect came in, and
   with no chipper left the catch threw at 100% HP while Mewtwo Recovered. With
   a revive in the Bag, Haunter is revived, switched back in, and chips. *)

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

let is_commands =
  equal_to ~printer:([%show: command list] [@ocaml.warning "-39"])

let target = 0.33

(* Night Shade at Lv100 against Mewtwo's 416 HP: a fixed 41%. *)
let night_shade : Chip_plan.move =
  {
    slot = 5;
    move_slot = 2;
    least = 0.41;
    most = 0.41;
    hits = [ { share = 0.41; chance = 1.0 } ];
  }

let policy : Catch_state.policy =
  {
    status_setter = Some { slot = 1; move_slot = 2; hp_floor = 0.35 };
    fallback_status_setter = None;
    status_tries = None;
    setup = None;
    heavy_chipper = None;
    false_swiper = None;
    wall = Some { slot = 5; heal_move_slot = None; hp_floor = 0.0 };
    ball_name = "luxury-ball";
    fallback_ball = None;
    max_balls = 60;
    foe_hp_target = target;
    foe_hp_rechip = target;
    reapply_status = true;
    max_turns = 180;
    send_in_order = [ 1; 2; 3; 4; 5 ];
    heal_item = false;
    medicines = [];
    heal_reserve = None;
    lasting_status_move = None;
    revives = [ "max-revive"; "revive" ];
    status_cures = [];
    chip_plan =
      Some
        {
          moves = [ night_shade ];
          hp_error = 1.0 /. 48.0;
          ko_risk = 0.05;
          ko_budget = 0.03;
          require_status = true;
        };
  }

let state ?(held = []) ?(fainted = []) ~active ~foe () =
  {
    (Catch_state.observed ~turn:5 ~active_slot:active
       ~active_hp_ratio:(Some 1.0) ~foe_hp_ratio:(Some foe)
       ~foe_status:(Some Paralyzed) ~balls_thrown:0)
    with
    fainted;
    medicines_left = held;
  }

let test_max_revive_first _ =
  assert_that
    (Catch_policy.decide policy
       (state
          ~held:[ ("revive", 3); ("max-revive", 1) ]
          ~fainted:[ 5 ] ~active:1 ~foe:1.0 ()))
    (is_command ~msg:"Max Revive on Haunter"
       (Revive { item = "max-revive"; slot = 5 }));
  assert_that
    (Catch_policy.decide policy
       (state
          ~held:[ ("revive", 3); ("max-revive", 0) ]
          ~fainted:[ 5 ] ~active:1 ~foe:1.0 ()))
    (is_command ~msg:"Revive, no Max Revive left"
       (Revive { item = "revive"; slot = 5 }))

(* At the target the wall is still the one meant to take the balls. *)
let test_wall_revived_for_balls _ =
  assert_that
    (Catch_policy.decide policy
       (state ~held:[ ("revive", 1) ] ~fainted:[ 5 ] ~active:1 ~foe:0.2 ()))
    (is_command ~msg:"Revive the wall" (Revive { item = "revive"; slot = 5 }))

let test_no_revives_configured _ =
  assert_that
    (Catch_policy.decide
       { policy with revives = [] }
       (state ~held:[ ("revive", 1) ] ~fainted:[ 5 ] ~active:1 ~foe:1.0 ()))
    (is_command ~msg:"a ball" (Throw_ball "luxury-ball"))

(* The battle, played by a small model: Haunter is out, Night Shade takes 41%,
   Mewtwo knocks Haunter out on the first chip and Recovers to full. [listed]
   is what the steps report the Bag holds; [real] what it does. *)
type model = {
  mutable active : int;
  mutable foe : float;
  mutable listed : (string * int) list;
  mutable real : (string * int) list;
  mutable faint_next_chip : bool;
  mutable pending : Catch_runner.event list;
  mutable commands : command list;
}

let count l item = Option.value ~default:0 (List.assoc_opt item l)
let set l item n = (item, n) :: List.remove_assoc item l

let revive m item =
  if count m.real item > 0 then (
    m.real <- set m.real item (count m.real item - 1);
    m.listed <- set m.listed item (count m.real item);
    Catch_runner.Done)
  else (
    m.listed <- set m.listed item 0;
    Catch_runner.Not_held)

let chip m =
  m.foe <- Float.max 0.01 (m.foe -. 0.41);
  if m.faint_next_chip then (
    m.faint_next_chip <- false;
    m.foe <- 1.0;
    m.pending <- [ Catch_runner.Forced_switch { fainted_slot = 5 } ])

let execute m cmd =
  m.commands <- cmd :: m.commands;
  match cmd with
  | Use_move 2 when m.active = 5 ->
      chip m;
      Ok Catch_runner.Done
  | Switch_to slot ->
      m.active <- slot;
      Ok Catch_runner.Done
  | Revive { item; _ } -> Ok (revive m item)
  | Throw_ball _ ->
      m.pending <- [ Catch_runner.Caught ];
      Ok Catch_runner.Done
  | Use_move _ | Heal_active | Use_medicine _ | Use_battle_item _ | Run_away
  | Pause_for_user _ ->
      Ok Catch_runner.Done

let next_event m () =
  match m.pending with
  | ev :: rest ->
      m.pending <- rest;
      Ok ev
  | [] ->
      Ok
        (Catch_runner.Action_menu
           (state ~held:m.listed ~active:m.active ~foe:m.foe ()))

let run_model ~listed ~real =
  let m =
    {
      active = 5;
      foe = 1.0;
      listed;
      real;
      faint_next_chip = true;
      pending = [];
      commands = [];
    }
  in
  let steps : Catch_runner.game_steps =
    {
      next_event = next_event m;
      execute = execute m;
      send_in =
        (fun slot ->
          m.active <- slot;
          Ok ());
    }
  in
  let lines = ref [] in
  let outcome =
    Catch_runner.run ~log:(fun l -> lines := l :: !lines) steps policy
  in
  (outcome, List.rev m.commands, List.rev !lines)

let caught = function Catch_runner.Caught _ -> true | _ -> false

let test_revive_switch_back_chip _ =
  let outcome, commands, _ =
    run_model ~listed:[ ("revive", 2) ] ~real:[ ("revive", 2) ]
  in
  assert_that (caught outcome) (equal_to ~printer:string_of_bool true);
  assert_that commands
    (is_commands
       [
         Use_move 2;
         Revive { item = "revive"; slot = 5 };
         Switch_to 5;
         Use_move 2;
         Use_move 2;
         Throw_ball "luxury-ball";
       ])

(* The steps count one, the Bag holds none: no turn, a log line, then balls. *)
let test_no_revive_in_bag_throws _ =
  let outcome, commands, lines = run_model ~listed:[ ("revive", 1) ] ~real:[] in
  assert_that (caught outcome) (equal_to ~printer:string_of_bool true);
  assert_that commands
    (is_commands
       [
         Use_move 2;
         Revive { item = "revive"; slot = 5 };
         Throw_ball "luxury-ball";
       ]);
  assert_that
    (List.mem "None of revive left: not chosen again" lines)
    (equal_to ~printer:string_of_bool true)

let test_none_listed_throws _ =
  let outcome, commands, _ = run_model ~listed:[] ~real:[] in
  assert_that (caught outcome) (equal_to ~printer:string_of_bool true);
  assert_that commands (is_commands [ Use_move 2; Throw_ball "luxury-ball" ])

let () =
  run_test_tt_main
    ("catch_revive"
    >::: [
           "Max Revive first" >:: test_max_revive_first;
           "wall revived for balls" >:: test_wall_revived_for_balls;
           "no revives configured" >:: test_no_revives_configured;
           "revive, switch back, chip" >:: test_revive_switch_back_chip;
           "no revive in the Bag throws" >:: test_no_revive_in_bag_throws;
           "none listed throws" >:: test_none_listed_throws;
         ])
