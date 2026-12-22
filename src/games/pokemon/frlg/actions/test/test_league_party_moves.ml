(* Populating party_moves before League battles on a fresh .start.ss start:
   Story_grind.level and ensure_party_moves_if_overworld populate party_moves so
   Lv 100 Lapras picks Ice Beam vs Lance's Dragons, Thunderbolt vs Lorelei's
   Water/Ice foes, and Surf vs Bruno's Onix instead of falling back to slot 1. *)

open OUnit2
open Matchers
open Frlg_actions
module S = Frlg_overworld_fixtures.Scripted_screen
module Party = Frlg_overworld_fixtures.Scripted_party

let strings = [%show: string list]

let lead_moves_of (party : Room_policy.member list option) =
  match party with Some (m :: _) -> m.moves | _ -> None

let expected_lapras_moves = [ "surf"; "ice-beam"; "thunderbolt"; "body-slam" ]

let lapras_party =
  Party.
    [
      member "LAPRAS" 100
        ~moves:[ "SURF"; "ICE BEAM"; "THUNDERBOLT"; "BODY SLAM" ];
    ]

let config : Checkpoint_state.config =
  {
    world = Frlg_overworld_fixtures.Frlg_world.pallet;
    gait = Walking;
    flee = (fun () -> Ok ());
    flags = (fun _ -> false);
    party = None;
    grind_cap = None;
    center = None;
    reload = (fun () -> Ok ());
    program_options = Run_options.none;
    default_frame_model = Wild_rng_plan.default_frame_model;
    rng_reset_mode = Rng_reset.Mgba;
    console_id = None;
    open_stage = Fun.const (Error "no living dex");
    log = ignore;
  }

let league_state map =
  let start : Pokemon_engine.Pose.observed =
    { at_map = map; at_tile = { x = 6; y = 7 }; faces = Some North }
  in
  Checkpoint_state.create config ~start:(Some start)

let battle_event id why : Pokemon_engine.Plan.event =
  {
    id;
    kind = Game (Battle { may_lose = false });
    way = None;
    why;
    skip_if = [];
    declared_after = None;
    once_per_save = false;
    time_limit_s = None;
  }

let lorelei_why =
  "Mail Glitch Lv 100 Lapras direct sweep of Lorelei \
   (TRAINER_ELITE_FOUR_LORELEI): Dewgong Lv52, Cloyster Lv51, Slowbro Lv52, \
   Jynx Lv54, Lapras Lv54; then the door north (6, 2) opens."

let bruno_why =
  "Mail Glitch Lv 100 Lapras direct sweep of Bruno (TRAINER_ELITE_FOUR_BRUNO): \
   Onix Lv51, Hitmonchan Lv53, Hitmonlee Lv53, Onix Lv54, Machamp Lv56; then \
   the door north (6, 2) opens."

let lance_why =
  "Mail Glitch Lv 100 Lapras direct sweep of Lance (TRAINER_ELITE_FOUR_LANCE): \
   Gyarados Lv56, Dragonair Lv54, Dragonair Lv54, Aerodactyl Lv58, Dragonite \
   Lv60; then the Champion's door north (6, 5) opens."

let marowak_why =
  "Marowak Lv30, a wild battle that can't be run from (StartMarowakBattle); \
   pokeguy KOs it with one Water Pulse (1:08:04). Then the spirit's text"

let lead_slots_of script =
  match script with
  | Some { Pokemon_battle.Battle_script.fallback = Attack { slots; _ }; _ } ->
      slots
  | _ -> assert_failure "expected an Attack battle script"

let test_level_populates_party_moves _ =
  let screen = S.create ~react:(Party.react lapras_party) () in
  let t = league_state "PokemonLeague_LancesRoom" in
  assert_that t.party_moves is_none;
  let ev = battle_event "lead_lv54_for_lance" "" in
  let args = [ ("slot", `Int 1); ("min", `Int 54) ] in
  let res = S.run screen (fun () -> Story_grind.level t ev args) in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that
    (lead_moves_of t.party_moves)
    (is_some_and (equal_to ~printer:strings expected_lapras_moves));
  (* Slot 0 = surf, 1 = ice-beam, 2 = thunderbolt, 3 = body-slam. *)
  let lance_slots =
    lead_slots_of
      (Checkpoint_battle_actions.story_script t
         (battle_event "lance_mail_glitch" lance_why))
  in
  let lorelei_slots =
    lead_slots_of
      (Checkpoint_battle_actions.story_script t
         (battle_event "lorelei_mail_glitch" lorelei_why))
  in
  let bruno_slots =
    lead_slots_of
      (Checkpoint_battle_actions.story_script t
         (battle_event "bruno_mail_glitch" bruno_why))
  in
  assert_that (List.hd lance_slots)
    (equal_to ~msg:"Ice Beam vs Lance" ~printer:string_of_int 1);
  assert_that (List.hd lorelei_slots)
    (equal_to ~msg:"Thunderbolt vs Lorelei" ~printer:string_of_int 2);
  assert_that (List.hd bruno_slots)
    (equal_to ~msg:"Surf vs Bruno" ~printer:string_of_int 0)

let test_ensure_party_moves_if_overworld _ =
  let screen = S.create ~react:(Party.react lapras_party) () in
  let t = league_state "PokemonLeague_LoreleisRoom" in
  S.run screen (fun () ->
      Effects.with_probes Frlg_readers.Screen_facts.probes (fun () ->
          Checkpoint_walks.ensure_party_moves_if_overworld t));
  assert_that
    (lead_moves_of t.party_moves)
    (is_some_and (equal_to ~printer:strings expected_lapras_moves));
  assert_that
    (Party.count screen Wire.Start)
    (equal_to ~msg:"opened menu once on overworld" ~printer:string_of_int 1)

let test_ensure_party_moves_skips_in_battle _ =
  let screen = S.create ~react:(Party.react lapras_party) () in
  S.show screen ~at_ms:0 S.Battle;
  let t = league_state "PokemonLeague_LoreleisRoom" in
  S.run screen (fun () ->
      Effects.with_probes Frlg_readers.Screen_facts.probes (fun () ->
          Checkpoint_walks.ensure_party_moves_if_overworld t));
  assert_that t.party_moves is_none;
  assert_that
    (Party.count screen Wire.Start)
    (equal_to ~msg:"no START press in battle" ~printer:string_of_int 0)

let test_foes_for_event_mail_glitch _ =
  let t = league_state "PokemonLeague_LancesRoom" in
  assert_that
    (Checkpoint_battle_actions.foes_for_event t
       (battle_event "lance_mail_glitch" lance_why))
    (equal_to ~printer:strings
       [ "gyarados"; "dragonair"; "dragonair"; "aerodactyl"; "dragonite" ]);
  assert_that
    (Checkpoint_battle_actions.foes_for_event t
       (battle_event "bruno_mail_glitch" bruno_why))
    (equal_to ~printer:strings
       [ "onix"; "hitmonchan"; "hitmonlee"; "onix"; "machamp" ]);
  assert_that
    (Checkpoint_battle_actions.foes_for_event t
       (battle_event "lorelei_mail_glitch" lorelei_why))
    (equal_to ~printer:strings
       [ "dewgong"; "cloyster"; "slowbro"; "jynx"; "lapras" ]);
  assert_that
    (Checkpoint_battle_actions.foes_for_event t
       (battle_event "marowak_ghost" marowak_why))
    (equal_to ~printer:strings [ "marowak" ])

let test_lapras_per_foe_selection _ =
  let lapras : Room_policy.member =
    {
      slot = 1;
      species = "lapras";
      level = Some 100;
      moves = Some [ "surf"; "ice-beam"; "thunderbolt"; "body-slam" ];
    }
  in
  let best_against foe =
    match Trainer_attackers.plan_for_foes ~foes:[ foe ] [ lapras ] with
    | Ok p -> List.hd p.lead
    | Error c -> assert_failure (c.code ^ ": " ^ c.detail)
  in
  assert_that (best_against "dragonite")
    (equal_to ~msg:"Ice Beam vs Dragonite" ~printer:string_of_int 1);
  assert_that (best_against "dewgong")
    (equal_to ~msg:"Thunderbolt vs Dewgong" ~printer:string_of_int 2);
  assert_that (best_against "lapras")
    (equal_to ~msg:"Thunderbolt vs Lapras" ~printer:string_of_int 2);
  assert_that (best_against "onix")
    (equal_to ~msg:"Surf vs Onix" ~printer:string_of_int 0)

let () =
  run_test_tt_main
    ("league_party_moves"
    >::: [
           "level populates party_moves" >:: test_level_populates_party_moves;
           "ensure_party_moves_if_overworld reads on overworld"
           >:: test_ensure_party_moves_if_overworld;
           "ensure_party_moves_if_overworld skips in battle"
           >:: test_ensure_party_moves_skips_in_battle;
           "foes_for_event ignores Lapras prefix before colon"
           >:: test_foes_for_event_mail_glitch;
           "Lapras per-foe move selection" >:: test_lapras_per_foe_selection;
         ])
