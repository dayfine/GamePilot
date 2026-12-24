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
  | Revive of { item : string; slot : int }
  | Use_battle_item of string
  | Run_away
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

(* Fixed damage (pret's dmgtolevel, Sonic Boom 20, Dragon Rage 40) against a
   Lv 70 Mewtwo with 31 HP IVs: 250 HP. One damage each, no critical hit. *)
let mewtwo : CCP.foe =
  {
    species = "mewtwo";
    level = 70;
    nature = 0 (* Hardy *);
    ivs =
      { hp = 31; attack = 10; defense = 10; spatk = 10; spdef = 10; speed = 10 };
  }

let haunter ?(slot = 5) moves : CCP.chipper =
  {
    slot;
    species = "haunter";
    level = 100;
    moves;
    attack = None;
    sp_attack = None;
    ko_risk = CCP.default_ko_risk;
    ko_budget = CCP.default_ko_budget;
  }

let console_haunter =
  haunter [ "hypnosis"; "night-shade"; "spite"; "mean-look" ]

let plan_on foe chipper =
  match CCP.plan tables ~ball:"luxury-ball" chipper foe with
  | Ok p -> p
  | Error e -> failwith e

let fixed_moves foe chipper =
  List.map
    (fun (m : Plan.move) -> (m.move_slot, m.least, m.most))
    (fst (plan_on foe chipper)).moves

let fixed_move_list =
  equal_to ~printer:(fun l ->
      String.concat "; "
        (List.map (fun (s, a, b) -> Printf.sprintf "%d: %g-%g" s a b) l))

let test_fixed_damage _ =
  let moves =
    fixed_moves mewtwo
      (haunter [ "sonic-boom"; "dragon-rage"; "seismic-toss"; "night-shade" ])
  in
  let at n = float_of_int n /. 250.0 in
  assert_that moves
    (fixed_move_list
       [
         (1, at 20, at 20);
         (2, at 40, at 40);
         (3, at 100, at 100);
         (4, at 100, at 100);
       ])

(* Night Shade knocks out only from its 100 HP or less. *)
let test_night_shade_ko _ =
  match (fst (plan_on mewtwo console_haunter)).moves with
  | [ m ] ->
      assert_that m.move_slot (equal_to ~printer:string_of_int 2);
      assert_that (Plan.ko_chance m (101.0 /. 250.0)) (near 0.0);
      assert_that (Plan.ko_chance m (100.0 /. 250.0)) (near 1.0)
  | _ -> assert_failure "Night Shade alone chips"

(* Night Shade does nothing to a Normal type, Seismic Toss and Sonic Boom
   nothing to a Ghost: neither is a chip there. *)
let test_fixed_damage_immune _ =
  let snorlax = { mewtwo with species = "snorlax"; level = 30 }
  and gengar = { mewtwo with species = "gengar"; level = 30 } in
  let chipper = haunter [ "night-shade"; "seismic-toss"; "sonic-boom" ] in
  assert_that
    (List.map (fun (s, _, _) -> s) (fixed_moves snorlax chipper))
    (equal_to
       ~printer:(fun l -> String.concat "," (List.map string_of_int l))
       [ 2; 3 ]);
  assert_that
    (List.map (fun (s, _, _) -> s) (fixed_moves gengar chipper))
    (equal_to
       ~printer:(fun l -> String.concat "," (List.map string_of_int l))
       [ 1 ])

(* The Mewtwo plan: Parasect (slot 1) Stun Spores first, Haunter (slot 5)
   walls and chips with Night Shade from the same slot, balls below the
   target; Stun Spore again only once the foe reads Healthy. *)
let mewtwo_policy () =
  CCP.apply ~log:ignore ~ball:"luxury-ball" console_haunter mewtwo
    (Frlg_actions.Catch_policies.phase1_policy ~ball_name:"luxury-ball"
       {
         Frlg_actions.Catch_policies.default_phase1_slots with
         spore_move = 2;
         wall_slot = Some 5;
         send_in_order = [ 5; 1; 2; 3; 4 ];
       })

let decide_on ?(balls = 0) p ~active ~segments ~status =
  CP.decide p
    (CS.observed ~turn:3 ~active_slot:active ~active_hp_ratio:(Some 1.0)
       ~foe_hp_ratio:(Some (float_of_int segments /. 12.0))
       ~foe_status:(Some status) ~balls_thrown:balls)

let test_ghost_wall_chips _ =
  let p = mewtwo_policy () in
  assert_that
    (Option.map (fun (w : CS.wall_config) -> w.slot) p.wall)
    (equal_to ~printer:[%show: int option] (Some 5));
  let d = decide_on p in
  assert_that
    (d ~active:1 ~segments:12 ~status:Healthy)
    (is_command (Use_move 2));
  assert_that
    (d ~active:1 ~segments:12 ~status:Paralyzed)
    (is_command (Switch_to 5));
  assert_that
    (d ~active:5 ~segments:12 ~status:Paralyzed)
    (is_command (Use_move 2));
  assert_that
    (d ~active:5 ~segments:7 ~status:Paralyzed)
    (is_command (Use_move 2));
  assert_that
    (d ~active:5 ~segments:5 ~status:Paralyzed)
    (is_command (Throw_ball "luxury-ball"));
  assert_that
    (d ~active:1 ~segments:5 ~status:Paralyzed)
    (is_command (Switch_to 5));
  assert_that
    (decide_on ~balls:3 p ~active:5 ~segments:9 ~status:Healthy)
    (is_command (Switch_to 1));
  assert_that
    (decide_on ~balls:3 p ~active:5 ~segments:9 ~status:Paralyzed)
    (is_command (Use_move 2))

let test_haunter_chipper_args _ =
  let args =
    match
      Yojson.Safe.from_string
        {|{"wall_slot": 5, "status_move": 2,
           "chipper": {"species": "haunter", "level": 100,
            "moves": ["hypnosis", "night-shade", "spite", "mean-look"]}}|}
    with
    | `Assoc fields -> fields
    | _ -> []
  in
  assert_that
    (Frlg_actions.Catch_slots.chipper ~where:"" args)
    (is_ok_and_holds
       (matching
          (Option.map (fun (c : CCP.chipper) -> (c.slot, c.species)))
          (equal_to ~printer:[%show: int * string] (5, "haunter"))))

(* AutoStory 11.01b: throw_only with a chipper. The Lv 42 Venusaur leading the
   party chips a healthy Lv 30 Snorlax with no status user, then throws: the
   shiny, whose stats the target gives, and a calibration miss alike. *)
let test_throw_only_chips_first _ =
  let snorlax = { mewtwo with species = "snorlax"; level = 30 } in
  let venusaur : CCP.chipper =
    {
      (haunter ~slot:1 [ "tackle"; "razor-leaf"; "leech-seed"; "vine-whip" ]) with
      species = "venusaur";
      level = 42;
    }
  in
  let capture =
    match
      Frlg_actions.Capture_plan.read ~where:""
        [ ("species", `String "snorlax"); ("ball", `String "great-ball") ]
    with
    | Ok c -> c
    | Error e -> failwith e
  in
  let throw_only = Frlg_actions.Wild_rng_plan.throw_only_policy capture in
  let shiny =
    CCP.apply ~log:ignore ~ball:"great-ball" venusaur snorlax throw_only
  in
  let weakening =
    Frlg_actions.Wild_rng_plan.Catch_policy
      {
        policy = throw_only;
        config = Frlg_actions.Battle_catch_steps.config_for throw_only;
      }
  in
  let miss ?(catch_mode = Frlg_actions.Wild_rng_plan.Throw_only) chipper =
    Frlg_actions.Static_targets.miss_catch ~log:ignore ~species:"snorlax"
      ~chipper ~catch_mode throw_only
  in
  let at p segments =
    CP.decide p
      (CS.observed ~turn:1 ~active_slot:1 ~active_hp_ratio:(Some 1.0)
         ~foe_hp_ratio:(Some (float_of_int segments /. 12.0))
         ~foe_status:(Some Healthy) ~balls_thrown:0)
  in
  List.iter
    (fun p ->
      assert_that (at p 12)
        (matching
           (function Use_move m -> Some (List.mem m [ 1; 2; 4 ]) | _ -> None)
           (equal_to ~printer:string_of_bool true));
      assert_that (at p 1) (is_command (Throw_ball "great-ball")))
    [ shiny; miss (Some venusaur) ];
  List.iter
    (fun p -> assert_that (at p 12) (is_command (Throw_ball "great-ball")))
    [ miss None; miss ~catch_mode:weakening (Some venusaur) ]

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
           "fixed damage" >:: test_fixed_damage;
           "Night Shade KO" >:: test_night_shade_ko;
           "fixed damage immune" >:: test_fixed_damage_immune;
           "Ghost wall chips" >:: test_ghost_wall_chips;
           "Haunter chipper args" >:: test_haunter_chipper_args;
           "throw_only chips first" >:: test_throw_only_chips_first;
         ])
