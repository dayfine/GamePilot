(* Deposit_target: pc_deposit's "to" read from plan JSON (one member, Boxes
   1-12, positions 0-29), and the living-dex slot of a species. *)

open OUnit2
open Matchers
open Frlg_actions
module D = Deposit_target

let stocks = Result.get_ok (Mart_plan.load ())

let decode json =
  match
    Action_requests.decode stocks "pc_deposit"
      (Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json)))
  with
  | Ok r -> Action_requests.to_string r
  | Error c -> Pokemon_engine.Failure.cause_to_string c

let species_order =
  let path =
    Result.get_ok
      (Repo_io.Repo_files.require
         "src/games/pokemon/frlg/assets/species_names_eng.txt")
  in
  Frlg_text.Species_names.load path

let evolutions = Result.get_ok (Living_dex_evolutions.load ())

(* Each choice as "Box b pos p" (pos from 0) with whose slot it is, in order. *)
let choices_text = function
  | Ok choices ->
      String.concat "; "
        (List.map
           (fun (c : D.choice) ->
             Printf.sprintf "%sBox %d pos %d"
               (Option.fold ~none:"" ~some:(fun s -> s ^ " ") c.stage)
               c.slot.box c.slot.pos)
           choices)
  | Error c -> Pokemon_engine.Failure.cause_to_string c

let reads json want =
  json >:: fun _ -> assert_that (decode json) (equal_to ~printer:Fun.id want)

let lands species to_ want =
  species ^ D.suffix (Some to_) >:: fun _ ->
  assert_that
    (choices_text (D.choices species_order evolutions species to_))
    (equal_to ~printer:Fun.id want)

let decoding =
  [
    reads {|{"species": ["ekans"]}|} "deposit ekans at the PC";
    reads {|{"species": ["ekans"], "to": "living_dex"}|}
      "deposit ekans at the PC, to its living-dex slot";
    reads {|{"species": ["ekans"], "to": {"box": 9, "pos": 13}}|}
      "deposit ekans at the PC, to Box 9 pos 14";
    reads {|{"members": [{"target_slot": 6}], "to": "living_dex"}|}
      "deposit (slot 6) at the PC, to its living-dex slot";
    reads {|{"member": "holding_no_mail", "to": {"box": 1, "pos": 0}}|}
      "deposit the member holding no Mail at the PC, to Box 1 pos 1";
    reads {|{"species": ["ekans", "pidgey"], "to": "living_dex"}|}
      "bad_args: pc_deposit: to stores one member, not 2.";
    reads {|{"species": ["ekans"], "to": {"box": 13, "pos": 0}}|}
      "bad_args: pc_deposit: to's box is 13, not 1..12.";
    reads {|{"species": ["ekans"], "to": {"box": 8, "pos": 30}}|}
      "bad_args: pc_deposit: to's pos is 30, not 0..29.";
    reads {|{"species": ["ekans"], "to": "first_free"}|}
      "bad_args: pc_deposit: to is {\"box\", \"pos\"}, {\"box\"}, \
       \"living_dex\", \"living_dex_if_free\" or \"living_dex_stage\".";
    reads {|{"species": ["wooper"], "to": {"box": 4}}|}
      "deposit wooper at the PC, to Box 4's first empty slot";
    reads {|{"species": ["wooper", "psyduck"], "to": {"box": 4}}|}
      "deposit wooper, psyduck at the PC, to Box 4's first empty slot";
    reads {|{"members": [{"target_slot": 5}], "to": {"box": 4}}|}
      "deposit (slot 5) at the PC, to Box 4's first empty slot";
    reads {|{"species": ["wooper"], "to": {"box": 13}}|}
      "bad_args: pc_deposit: to's box is 13, not 1..12.";
    reads {|{"species": ["fearow"], "to": "living_dex_if_free"}|}
      "deposit fearow at the PC, to its living-dex slot when free";
  ]

let slots =
  [
    lands "bulbasaur" D.Living_dex "bulbasaur Box 8 pos 0";
    lands "ekans" D.Living_dex "ekans Box 8 pos 22";
    lands "dragonite" D.Living_dex "dragonite Box 12 pos 28";
    lands "mew" D.Living_dex
      "no_living_dex_slot: mew has no living-dex slot (dex #1-#150, or an FRLG \
       species past #151)";
    lands "chikorita" D.Living_dex
      "no_living_dex_slot: chikorita has no living-dex slot (dex #1-#150, or \
       an FRLG species past #151)";
    lands "mew" (D.Slot { box = 4; pos = 7 }) "Box 4 pos 7";
    lands "wooper" (D.Box 4)
      "box_deposit: Box 4's first empty slot is the game's choice, not a named \
       slot";
    lands "fearow" D.Living_dex_if_free "fearow Box 8 pos 21";
    lands "larvitar" D.Living_dex "larvitar Box 6 pos 27";
    lands "larvitar" D.Living_dex_if_free
      "larvitar Box 6 pos 27; pupitar Box 6 pos 28; tyranitar Box 6 pos 29";
    lands "pupitar" D.Living_dex_if_free
      "pupitar Box 6 pos 28; tyranitar Box 6 pos 29";
    lands "onix" D.Living_dex_if_free "onix Box 11 pos 4; steelix Box 6 pos 0";
    lands "phanpy" D.Living_dex_if_free
      "phanpy Box 6 pos 15; donphan Box 6 pos 16";
    lands "sentret" D.Living_dex_if_free
      "sentret Box 5 pos 0; furret Box 5 pos 1";
    lands "mew" D.Living_dex_if_free
      "no_living_dex_slot: mew has no living-dex slot (dex #1-#150, or an FRLG \
       species past #151)";
  ]

(* Later stages from a small evolution list: a chain, a branch, a stage
   reached from the middle, and a last stage. *)
let pairs =
  [
    ("oddish", "gloom");
    ("gloom", "vileplume");
    ("eevee", "vaporeon");
    ("eevee", "jolteon");
  ]

let evolves species want =
  "later stages of " ^ species >:: fun _ ->
  assert_that
    (Living_dex_evolutions.later_stages pairs species)
    (equal_to ~printer:(String.concat ", ") want)

let later =
  [
    evolves "oddish" [ "gloom"; "vileplume" ];
    evolves "gloom" [ "vileplume" ];
    evolves "eevee" [ "vaporeon"; "jolteon" ];
    evolves "vileplume" [];
  ]

let says (c : D.choice) want =
  want >:: fun _ ->
  assert_that (D.choice_text c) (equal_to ~printer:Fun.id want)

let texts =
  [
    says
      { slot = { box = 6; pos = 28 }; stage = Some "pupitar" }
      "pupitar's living-dex slot Box 6 pos 29";
    says { slot = { box = 9; pos = 13 }; stage = None } "Box 9 pos 14";
  ]

(* What deposit_to's living_dex_if_free deposits by the PC when Party_to_box
   failed: the targets shown as "species" or "species@slot", or "none". *)
let falls_back to_ code want =
  let targets = [ Pc_deposit_steps.in_slot ~slot:2 "fearow" ] in
  let text (t : Pc_deposit_steps.target) =
    match t.slot with
    | Some n -> Printf.sprintf "%s@%d" t.species n
    | None -> t.species
  in
  let got =
    match
      D.fallback to_ targets (Pokemon_engine.Failure.cause code "detail")
    with
    | Some plain -> String.concat ", " (List.map text plain)
    | None -> "none"
  in
  D.suffix (Some to_) ^ " on " ^ code >:: fun _ ->
  assert_that got (equal_to ~printer:Fun.id want)

let fallbacks =
  [
    falls_back D.Living_dex_if_free "deposit_slot_occupied" "fearow@2";
    falls_back D.Living_dex_if_free "no_living_dex_slot" "fearow@2";
    falls_back D.Living_dex_if_free "move_slot_occupied" "fearow";
    falls_back D.Living_dex_if_free "party_return_failed" "none";
    falls_back D.Living_dex_if_free "move_menu_unexpected" "none";
    falls_back D.Living_dex "deposit_slot_occupied" "none";
    falls_back D.Living_dex "move_slot_occupied" "none";
  ]

let decode_with options json =
  let options =
    Result.get_ok
      (Run_options.check
         [ Evolve_catch.declared; Evolve_catch.stage_declared ]
         options)
  in
  match
    Action_requests.decode ~options stocks "pc_deposit"
      (Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json)))
  with
  | Ok r -> Action_requests.to_string r
  | Error c -> Pokemon_engine.Failure.cause_to_string c

let reads_with options json want =
  json ^ " with " ^ String.concat "," (List.map fst options) >:: fun _ ->
  assert_that (decode_with options json) (equal_to ~printer:Fun.id want)

let stage_json =
  {|{"species": ["abra"], "evolved": true, "to": "living_dex_stage"}|}

let stages =
  [
    reads_with
      [ ("evolve", "kadabra:16"); ("stage", "alakazam") ]
      stage_json "deposit kadabra at the PC, to alakazam's living-dex slot";
    reads_with [] stage_json "deposit abra at the PC, to its living-dex slot";
    reads_with
      [ ("stage", "abra") ]
      stage_json "deposit abra at the PC, to abra's living-dex slot";
    lands "kadabra" (D.Stage "alakazam") "alakazam Box 10 pos 4";
    lands "abra" (D.Stage "mew")
      "no_living_dex_slot: mew has no living-dex slot (dex #1-#150, or an FRLG \
       species past #151)";
    falls_back (D.Stage "alakazam") "deposit_slot_occupied" "none";
    falls_back (D.Stage "alakazam") "move_slot_occupied" "none";
  ]

let () =
  run_test_tt_main
    ("deposit target" >::: decoding @ slots @ later @ texts @ fallbacks @ stages)
