(* frlg.egg_rng's plans under the parent, species, ditto and deposit_as
   options (Frlg_checkpoints.Egg_parent_plan): what each egg_role event becomes,
   and every plan still loads. *)

open OUnit2
open Matchers
open Frlg_series
module E = Frlg_checkpoints.Egg_parent_plan

let plan_dir =
  Result.get_ok
    (Repo_io.Repo_files.require "src/games/pokemon/frlg/programs/egg_rng/plans")

let options pairs =
  List.fold_left (fun o (k, v) -> Run_options.set o k v) Run_options.none pairs

(* The living dex's layout for the species these tests name. *)
let slots =
  [
    ("blastoise", (8, 8));
    ("pikachu", (8, 24));
    ("hitmonlee", (11, 15));
    ("ditto", (12, 11));
  ]

let slot_of s =
  match List.assoc_opt s slots with
  | Some (box, pos) -> Ok { Frlg_actions.Living_dex_plan.box; pos }
  | None -> Error (s ^ ": no slot in the test")

let read id =
  Result.get_ok
    (Repo_io.Json_file.read (Filename.concat plan_dir (id ^ ".plan.json")))

let event_list json =
  match json with
  | `Assoc top -> (
      match List.assoc_opt "checkpoint" top with
      | Some (`Assoc cp) -> (
          match List.assoc_opt "events" cp with Some (`List l) -> l | _ -> [])
      | _ -> [])
  | _ -> []

let field key = function `Assoc f -> List.assoc_opt key f | _ -> None

(* Each event's id and args, compact, of the plan rewritten. *)
let rewritten ?(pairs = []) id =
  match E.rewrite ~options:(options pairs) ~slot_of (read id) with
  | Error e -> assert_failure e
  | Ok json ->
      List.filter_map
        (fun e ->
          match (field "id" e, field "args" e) with
          | Some (`String id), Some args -> Some (id, Yojson.Safe.to_string args)
          | Some (`String id), None -> Some (id, "")
          | _ -> None)
        (event_list json)

let args ?pairs id event =
  match List.assoc_opt event (rewritten ?pairs id) with
  | Some a -> a
  | None -> "<dropped>"

let string = equal_to ~printer:Fun.id
let bool = equal_to ~printer:string_of_bool
let pikachu = [ ("parent", "pikachu") ]
let pikachu_party = ("ditto", "party") :: pikachu
let lee = [ ("parent", "hitmonlee") ]
let lee_daycare = ("ditto", "daycare") :: lee

(* The traded Mr. Mime, kept in Box 1: its living-dex slot is its egg's. *)
let boxed_mime = [ ("parent", "mr-mime"); ("parent_slot", "1/3") ]

let parent_slot_tests =
  let refused slot =
    let pairs = [ ("parent", "mr-mime"); ("parent_slot", slot) ] in
    Result.is_error
      (E.rewrite ~options:(options pairs) ~slot_of (read "00-parents-in"))
  in
  [
    ( "parent_slot: taken from that slot, no living-dex slot looked up"
    >:: fun _ ->
      assert_that
        (args ~pairs:boxed_mime "00-parents-in" "withdraw_parent")
        (string {|{"species":["mr-mime"],"from":[{"box":1,"pos":3}]}|}) );
    ( "parent_slot: put back in that slot" >:: fun _ ->
      assert_that
        (args ~pairs:boxed_mime "05-parents-out" "deposit_parent")
        (string {|{"species":["mr-mime"],"to":{"box":1,"pos":3}}|}) );
    ( "parent_slot: the hatched shiny still goes to its living-dex slot"
    >:: fun _ ->
      assert_that
        (args ~pairs:boxed_mime "04-egg-deposit" "deposit-shiny")
        (string {|{"species":["mr-mime"],"to":"living_dex"}|}) );
    ( "parent_slot that names no slot of Boxes 1-12 is refused" >:: fun _ ->
      List.iter
        (fun slot -> assert_that (refused slot) (bool true))
        [ "1"; "0/3"; "13/3"; "1/30"; "1/-1"; "1/3/4"; "one/3" ] );
  ]

let parents_in_tests =
  [
    ( "the plan's own: Blastoise from 8/8, then the Ditto" >:: fun _ ->
      assert_that
        (args "00-parents-in" "withdraw_parent")
        (string {|{"species":["blastoise"],"from":[{"box":8,"pos":8}]}|});
      assert_that
        (args ~pairs:[ ("ditto", "party") ] "00-parents-in" "leave_parents")
        (string {|{"species":["blastoise","ditto"]}|}) );
    ( "parent=pikachu ditto=party: its slot, left with the Ditto" >:: fun _ ->
      assert_that
        (args ~pairs:pikachu_party "00-parents-in" "withdraw_parent")
        (string {|{"species":["pikachu"],"from":[{"box":8,"pos":24}]}|});
      assert_that
        (args ~pairs:pikachu_party "00-parents-in" "leave_parents")
        (string {|{"species":["pikachu","ditto"]}|}) );
    ( "no ditto option, daycare or back: only the parent is left, the Ditto \
       said to be there"
    >:: fun _ ->
      List.iter
        (fun pairs ->
          assert_that
            (args ~pairs "00-parents-in" "leave_parents")
            (string {|{"species":["hitmonlee"],"ditto_there":true}|}))
        [ lee; lee_daycare; ("ditto", "back") :: lee ] );
  ]

let parents_out_tests =
  [
    ( "ditto=party: the parent from her first row, the Ditto last" >:: fun _ ->
      assert_that
        (args ~pairs:pikachu_party "05-parents-out" "take_parent")
        (string {|{"species":"pikachu"}|});
      assert_that
        (args ~pairs:pikachu_party "05-parents-out" "take_ditto")
        (string {|{"species":"ditto","last":true}|});
      assert_that
        (args ~pairs:pikachu_party "05-parents-out" "deposit_parent")
        (string {|{"species":["pikachu"],"to":"living_dex"}|}) );
    ( "no ditto option, or daycare: the parent from her second row, the Ditto \
       stays"
    >:: fun _ ->
      List.iter
        (fun pairs ->
          assert_that
            (args ~pairs "05-parents-out" "take_parent")
            (string {|{"species":"hitmonlee","row":2}|});
          assert_that
            (args ~pairs "05-parents-out" "take_ditto")
            (string "<dropped>"))
        [ lee; lee_daycare ] );
    ( "ditto=back: the parent from her second row, then the Ditto" >:: fun _ ->
      let pairs = [ ("parent", "pikachu"); ("ditto", "back") ] in
      assert_that
        (args ~pairs "05-parents-out" "take_parent")
        (string {|{"species":"pikachu","row":2}|});
      assert_that
        (args ~pairs "05-parents-out" "take_ditto")
        (string {|{"species":"ditto","last":true}|}) );
  ]

let deposit_tests =
  [
    ( "the plan's own: Squirtle candied to Wartortle" >:: fun _ ->
      assert_that
        (args "04-egg-deposit" "evolve-shiny")
        (string
           {|{"species":"squirtle","target_level":16,"evolve":true,"expect_species":"wartortle"}|});
      assert_that
        (args "04-egg-deposit" "deposit-shiny")
        (string {|{"species":["wartortle"],"to":"living_dex"}|}) );
    ( "parent=pikachu: the Pichu to its own slot, no candies" >:: fun _ ->
      assert_that
        (args ~pairs:pikachu "04-egg-deposit" "evolve-shiny")
        (string "<dropped>");
      assert_that
        (args ~pairs:pikachu "04-egg-deposit" "deposit-shiny")
        (string {|{"species":["pichu"],"to":"living_dex"}|}) );
    ( "deposit_as=hitmonlee: the Tyrogue candied to 20" >:: fun _ ->
      let pairs = ("deposit_as", "hitmonlee") :: lee_daycare in
      assert_that
        (args ~pairs "04-egg-deposit" "evolve-shiny")
        (string
           {|{"species":"tyrogue","target_level":20,"evolve":true,"expect_species":"hitmonlee"}|})
    );
    ( "deposit_as=jynx: the Smoochum candied to 30, stored as Jynx" >:: fun _ ->
      let pairs = [ ("parent", "jynx"); ("deposit_as", "jynx") ] in
      assert_that
        (args ~pairs "04-egg-deposit" "evolve-shiny")
        (string
           {|{"species":"smoochum","target_level":30,"evolve":true,"expect_species":"jynx"}|});
      assert_that
        (args ~pairs "04-egg-deposit" "deposit-shiny")
        (string {|{"species":["jynx"],"to":"living_dex"}|}) );
    ( "deposit_as no stage of the egg is refused" >:: fun _ ->
      let pairs = [ ("parent", "pikachu"); ("deposit_as", "wartortle") ] in
      assert_that
        (Result.is_error
           (E.rewrite ~options:(options pairs) ~slot_of (read "04-egg-deposit")))
        (bool true) );
    ( "a plan with no egg_role ignores another program's species" >:: fun _ ->
      let pairs = [ ("species", "magikarp") ] in
      assert_that
        (Result.is_ok
           (E.rewrite ~options:(options pairs) ~slot_of (read "01-egg-prep")))
        (bool true) );
  ]

let ids =
  [
    "00-ditto-out";
    "00-parents-in";
    "01-egg-prep";
    "02-egg-held";
    "02-pond-catch-to-box";
    "03-egg-pickup";
    "04-egg-deposit";
    "05-parents-out";
  ]

(* With the real living-dex layout and species names (Plan_dir.load_plan). *)
let load_tests =
  List.concat_map
    (fun (name, pairs) ->
      List.map
        (fun id ->
          Printf.sprintf "%s loads with %s" id name >:: fun _ ->
          match Plan_dir.load_plan ~options:(options pairs) ~plan_dir id with
          | Ok _ -> ()
          | Error e -> assert_failure e)
        ids)
    [
      ("no options", []);
      ("parent=pikachu", pikachu);
      ("parent=pikachu ditto=party", pikachu_party);
      ("parent=hitmonlee ditto=daycare", lee_daycare);
      ("parent=mr-mime parent_slot=1/3", boxed_mime);
      ( "species=elekid deposit_as=electabuzz",
        [ ("species", "elekid"); ("deposit_as", "electabuzz") ] );
      ( "parent=jynx deposit_as=jynx",
        [ ("parent", "jynx"); ("deposit_as", "jynx") ] );
    ]

let () =
  run_test_tt_main
    ("egg_parent_plans"
    >::: parent_slot_tests @ parents_in_tests @ parents_out_tests
         @ deposit_tests @ load_tests)
