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
let lee_daycare = [ ("parent", "hitmonlee"); ("ditto", "daycare") ]

let parents_in_tests =
  [
    ( "the plan's own: Blastoise from 8/8, then the Ditto" >:: fun _ ->
      assert_that
        (args "00-parents-in" "withdraw_parent")
        (string {|{"species":["blastoise"],"from":[{"box":8,"pos":8}]}|});
      assert_that
        (args "00-parents-in" "leave_parents")
        (string {|{"species":["blastoise","ditto"]}|}) );
    ( "parent=pikachu: its slot, left with the Ditto" >:: fun _ ->
      assert_that
        (args ~pairs:pikachu "00-parents-in" "withdraw_parent")
        (string {|{"species":["pikachu"],"from":[{"box":8,"pos":24}]}|});
      assert_that
        (args ~pairs:pikachu "00-parents-in" "leave_parents")
        (string {|{"species":["pikachu","ditto"]}|}) );
    ( "ditto=daycare: only the parent is left" >:: fun _ ->
      assert_that
        (args ~pairs:lee_daycare "00-parents-in" "leave_parents")
        (string {|{"species":["hitmonlee"]}|}) );
  ]

let parents_out_tests =
  [
    ( "ditto=party: the parent from her first row, the Ditto last" >:: fun _ ->
      assert_that
        (args ~pairs:pikachu "05-parents-out" "take_parent")
        (string {|{"species":"pikachu"}|});
      assert_that
        (args ~pairs:pikachu "05-parents-out" "take_ditto")
        (string {|{"species":"ditto","last":true}|});
      assert_that
        (args ~pairs:pikachu "05-parents-out" "deposit_parent")
        (string {|{"species":["pikachu"],"to":"living_dex"}|}) );
    ( "ditto=daycare: the parent from her second row, the Ditto stays"
    >:: fun _ ->
      assert_that
        (args ~pairs:lee_daycare "05-parents-out" "take_parent")
        (string {|{"species":"hitmonlee","row":2}|});
      assert_that
        (args ~pairs:lee_daycare "05-parents-out" "take_ditto")
        (string "<dropped>") );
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
        (string {|{"species":["wartortle"],"to":"living_dex_if_free"}|}) );
    ( "parent=pikachu: the Pichu to its own slot, no candies" >:: fun _ ->
      assert_that
        (args ~pairs:pikachu "04-egg-deposit" "evolve-shiny")
        (string "<dropped>");
      assert_that
        (args ~pairs:pikachu "04-egg-deposit" "deposit-shiny")
        (string {|{"species":["pichu"],"to":"living_dex_if_free"}|}) );
    ( "deposit_as=hitmonlee: the Tyrogue candied to 20" >:: fun _ ->
      let pairs = ("deposit_as", "hitmonlee") :: lee_daycare in
      assert_that
        (args ~pairs "04-egg-deposit" "evolve-shiny")
        (string
           {|{"species":"tyrogue","target_level":20,"evolve":true,"expect_species":"hitmonlee"}|})
    );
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
      ("parent=hitmonlee ditto=daycare", lee_daycare);
      ( "species=elekid deposit_as=electabuzz",
        [ ("species", "elekid"); ("deposit_as", "electabuzz") ] );
    ]

let () =
  run_test_tt_main
    ("egg_parent_plans"
    >::: parents_in_tests @ parents_out_tests @ deposit_tests @ load_tests)
