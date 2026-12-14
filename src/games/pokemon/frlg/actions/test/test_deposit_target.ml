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

let slot_text = function
  | Ok (s : Living_dex_plan.slot) -> Printf.sprintf "Box %d pos %d" s.box s.pos
  | Error c -> Pokemon_engine.Failure.cause_to_string c

let reads json want =
  json >:: fun _ -> assert_that (decode json) (equal_to ~printer:Fun.id want)

let lands species to_ want =
  species >:: fun _ ->
  assert_that
    (slot_text (D.slot species_order species to_))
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
      "bad_args: pc_deposit: to is {\"box\", \"pos\"}, \"living_dex\" or \
       \"living_dex_if_free\".";
    reads {|{"species": ["fearow"], "to": "living_dex_if_free"}|}
      "deposit fearow at the PC, to its living-dex slot when free";
  ]

let slots =
  [
    lands "bulbasaur" D.Living_dex "Box 8 pos 0";
    lands "ekans" D.Living_dex "Box 8 pos 22";
    lands "dragonite" D.Living_dex "Box 12 pos 28";
    lands "mew" D.Living_dex
      "no_living_dex_slot: mew has no living-dex slot (dex #1-#150, or an FRLG \
       species past #151)";
    lands "chikorita" D.Living_dex
      "no_living_dex_slot: chikorita has no living-dex slot (dex #1-#150, or \
       an FRLG species past #151)";
    lands "mew" (D.Slot { box = 4; pos = 7 }) "Box 4 pos 7";
    lands "fearow" D.Living_dex_if_free "Box 8 pos 21";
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

let () = run_test_tt_main ("deposit target" >::: decoding @ slots @ fallbacks)
