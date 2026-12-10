(* Unit tests for Catch_chip_plan and Catch_slots' chipper: the shiny Ho-Oh
   the static RNG targets (Lv 70, Gentle, IVs 6/27/13/12/25/9: 232 HP, 126
   Def, 261 Sp. Def) against console B's Lv 100 Blastoise (Bite, Strength,
   Surf, Blizzard), worked out from the repo's tables, then the catch
   policy's choice with it. *)

open OUnit2
open Matchers
module CCP = Frlg_actions.Catch_chip_plan
module CS = Pokemon_catch.Catch_state
module Plan = Pokemon_catch.Chip_plan
module CP = Pokemon_catch.Catch_policy

type command = CS.command =
  | Use_move of int
  | Switch_to of int
  | Throw_ball of string
  | Heal_active
  | Use_medicine of string
  | Pause_for_user of string
[@@deriving show]

let is_command = equal_to ~printer:show_command

let ho_oh : CCP.foe =
  {
    species = "ho-oh";
    level = 70;
    nature = 21 (* Gentle *);
    ivs =
      { hp = 6; attack = 27; defense = 13; spatk = 12; spdef = 25; speed = 9 };
  }

let blastoise ?attack ?sp_attack ?(ko_risk = CCP.default_ko_risk) () :
    CCP.chipper =
  {
    slot = 3;
    species = "blastoise";
    level = 100;
    moves = [ "bite"; "strength"; "surf"; "blizzard" ];
    attack;
    sp_attack;
    ko_risk;
    ko_budget = CCP.default_ko_budget;
  }

let tables = match CCP.load_tables () with Ok t -> t | Error e -> failwith e

let plan chipper =
  match CCP.plan tables ~ball:"luxury-ball" chipper ho_oh with
  | Ok p -> p
  | Error e -> failwith e

let hp n = float_of_int n /. 232.0
let near x = float_equal ~epsilon:1e-9 x

let check_move (m : Plan.move) ~move_slot ~least ~most =
  assert_that m.move_slot (equal_to ~printer:string_of_int move_slot);
  assert_that m.least (near (hp least));
  assert_that m.most (near (hp most))

(* Stats unknown: Bite 27-128 HP, Strength 70-344, Surf 127-606, Blizzard
   52-254 (freeze-hit counts; Ice is x2 then x0.5 on Fire/Flying). *)
let test_bounds_unknown_stats _ =
  let chip, target = plan (blastoise ()) in
  assert_that target (near (5.0 /. 12.0));
  match chip.moves with
  | [ bite; strength; surf; blizzard ] ->
      check_move bite ~move_slot:1 ~least:27 ~most:128;
      check_move strength ~move_slot:2 ~least:70 ~most:344;
      check_move surf ~move_slot:3 ~least:127 ~most:606;
      check_move blizzard ~move_slot:4 ~least:52 ~most:254
  | _ -> assert_failure "four chip moves"

let policy chipper =
  CCP.apply ~log:ignore ~ball:"luxury-ball" chipper ho_oh
    {
      (Frlg_actions.Catch_policies.phase1_policy ~ball_name:"luxury-ball"
         {
           Frlg_actions.Catch_policies.default_phase1_slots with
           spore_move = 2;
           wall_slot = Some 3;
         })
      with
      CS.send_in_order = [ 3; 1; 2 ];
    }

let decide ?(out = []) ?(spent = 0.0) p ~active ~segments =
  CP.decide p
    {
      (CS.observed ~turn:3 ~active_slot:active ~active_hp_ratio:(Some 1.0)
         ~foe_hp_ratio:(Some (float_of_int segments /. 12.0))
         ~foe_status:(Some Paralyzed) ~balls_thrown:1)
      with
      moves_out = List.map (fun m -> (3, m)) out;
      ko_risk_spent = spent;
    }

(* Unknown stats: Bite's crit (55%) could knock out a foe just above half, so
   after a Recover (7/12 read) it is a risky chip: taken while the battle's
   budget lasts, else the catch throws; from 8/12 up it Bites safely. *)
let test_unknown_stats_after_recover _ =
  let p = policy (blastoise ()) in
  assert_that (decide p ~active:3 ~segments:7) (is_command (Use_move 1));
  assert_that
    (decide ~spent:0.03 p ~active:3 ~segments:7)
    (is_command (Throw_ball "luxury-ball"));
  assert_that (decide p ~active:3 ~segments:8) (is_command (Use_move 1));
  assert_that (decide p ~active:1 ~segments:12) (is_command (Switch_to 3))

(* With its summary's stats (Atk 250, Sp. Atk 230) Bite's crit is 43%: it
   Bites after a Recover; at full HP Blizzard (most 85%) is the strongest safe. *)
let test_known_stats_after_recover _ =
  let p = policy (blastoise ~attack:250 ~sp_attack:230 ()) in
  assert_that (decide p ~active:3 ~segments:7) (is_command (Use_move 1));
  assert_that (decide p ~active:3 ~segments:12) (is_command (Use_move 4));
  assert_that
    (decide p ~active:3 ~segments:5)
    (is_command (Throw_ball "luxury-ball"))

(* Console B's Blastoise (Atk 204, Sp. Atk 221): Bite 37-96 HP (most 41%),
   Blizzard 73-190 (82%). Bite after a Recover (7/12) and at 6/12 (a true 97
   HP at least); Blizzard only from 11/12 up. *)
let test_console_blastoise _ =
  let p = policy (blastoise ~attack:204 ~sp_attack:221 ()) in
  assert_that (decide p ~active:3 ~segments:7) (is_command (Use_move 1));
  assert_that (decide p ~active:3 ~segments:6) (is_command (Use_move 1));
  assert_that (decide p ~active:3 ~segments:10) (is_command (Use_move 1));
  assert_that (decide p ~active:3 ~segments:11) (is_command (Use_move 4));
  assert_that (decide p ~active:3 ~segments:12) (is_command (Use_move 4))

let console = blastoise ~attack:204 ~sp_attack:221

(* From a full read (a true 11/12 at least) 12 of Strength's 16 critical rolls
   knock Ho-Oh out: 12/256, under 5%; Surf's: 47%. *)
let test_ko_chance_from_full _ =
  let chip, _ = plan (console ()) in
  let ko slot =
    let m = List.find (fun (m : Plan.move) -> m.move_slot = slot) chip.moves in
    Plan.ko_chance m (11.0 /. 12.0)
  in
  assert_that (ko 1) (near 0.0);
  assert_that (ko 2) (near (12.0 /. 256.0));
  assert_that (ko 4) (near 0.0);
  assert_that (ko 3) (gt (module Float_ord) 0.4)

(* Bite and Blizzard out of PP (the live Ho-Oh): Strength from full, not after
   a hit or a Recover, nor once the battle's 3% is spent; at a 2% cap not
   even from full. *)
let test_strength_when_bite_out _ =
  let out = [ 1; 4 ] and p = policy (console ()) in
  let ball = is_command (Throw_ball "luxury-ball") in
  assert_that (decide ~out p ~active:3 ~segments:12) (is_command (Use_move 2));
  assert_that (decide ~out p ~active:3 ~segments:11) ball;
  assert_that (decide ~out p ~active:3 ~segments:7) ball;
  assert_that (decide ~out ~spent:0.047 p ~active:3 ~segments:12) ball;
  assert_that
    (decide ~out (policy (console ~ko_risk:0.02 ())) ~active:3 ~segments:12)
    ball

(* Surf (75-197%) is never a chip, even from full. *)
let test_surf_refused _ =
  assert_that
    (decide ~out:[ 1; 2; 4 ] (policy (console ())) ~active:3 ~segments:12)
    (is_command (Throw_ball "luxury-ball"))

let test_chipper_needs_wall _ =
  let args =
    match
      Yojson.Safe.from_string
        {|{"chipper": {"species": "blastoise", "level": 100,
            "moves": ["bite", "strength"]}}|}
    with
    | `Assoc fields -> fields
    | _ -> []
  in
  assert_that (Frlg_actions.Catch_slots.chipper ~where:"" args) is_error;
  assert_that
    (Frlg_actions.Catch_slots.chipper ~where:"" (("wall_slot", `Int 3) :: args))
    (is_ok_and_holds
       (matching
          (Option.map (fun (c : CCP.chipper) -> c.slot))
          (equal_to ~printer:string_of_int 3)))

let () =
  run_test_tt_main
    ("catch_chip_plan"
    >::: [
           "bounds, unknown stats" >:: test_bounds_unknown_stats;
           "unknown stats after Recover" >:: test_unknown_stats_after_recover;
           "known stats after Recover" >:: test_known_stats_after_recover;
           "console Blastoise" >:: test_console_blastoise;
           "KO chance from full" >:: test_ko_chance_from_full;
           "Strength when Bite out" >:: test_strength_when_bite_out;
           "Surf refused" >:: test_surf_refused;
           "chipper needs wall" >:: test_chipper_needs_wall;
         ])
