(* The run options over an egg_rng plan's egg: species, compatibility,
   parents and the held pin. *)

open OUnit2
open Matchers
open Frlg_actions
module S = Frlg_rng.Egg_search

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let fallback : Wild_rng_plan.trainer_ids =
  { tid = Some 12345; sid = Some 54321 }

let options pairs =
  List.fold_left (fun o (k, v) -> Run_options.set o k v) Run_options.none pairs

(* 02-egg-held's args, cut to what decides the egg. *)
let held_args =
  {|{"phase": "held", "compatibility": "low", "egg_species": "squirtle",
     "species_option": "species",
     "parent_a_ivs": [31, 26, 22, 28, 29, 29],
     "parent_b_ivs": [25, 5, 4, 13, 3, 25]}|}

let decode ?(args = held_args) pairs =
  Egg_rng_plan.decode ~options:(options pairs) ~fallback
    ~default_frame_model:"switch" (obj args)

let decoded ?args pairs f =
  match decode ?args pairs with
  | Ok p -> f p
  | Error _ -> assert_failure "does not decode"

let string = equal_to ~printer:Fun.id
let bool = equal_to ~printer:string_of_bool
let int = equal_to ~printer:string_of_int
let compatibility c (p : Egg_rng_plan.plan) = p.compatibility = c

let ditto : Frlg_rng.Pokemon_generation.ivs =
  { hp = 25; attack = 5; defense = 4; spatk = 13; spdef = 3; speed = 25 }

let pikachu : Frlg_rng.Pokemon_generation.ivs =
  { hp = 1; attack = 2; defense = 3; spatk = 4; spdef = 5; speed = 6 }

let parents (p : Egg_rng_plan.plan) = p.parents

let species_tests =
  [
    ( "without options the plan's egg stays" >:: fun _ ->
      decoded [] (fun p ->
          assert_that p.species (string "squirtle");
          assert_that (Option.is_some (parents p)) (bool true)) );
    ( "the species option picks another egg" >:: fun _ ->
      decoded
        [ ("species", "pichu") ]
        (fun p -> assert_that p.species (string "pichu")) );
    ( "another egg drops the plan's parents without parent_ivs" >:: fun _ ->
      decoded
        [ ("species", "pichu") ]
        (fun p -> assert_that (Option.is_none (parents p)) (bool true)) );
    ( "ditto=party: parent_ivs gives the first parent, the Ditto second"
    >:: fun _ ->
      decoded
        [
          ("species", "pichu"); ("parent_ivs", "1/2/3/4/5/6"); ("ditto", "party");
        ]
        (fun p ->
          match parents p with
          | Some { parent_a; parent_b } ->
              assert_that (parent_a = pikachu && parent_b = ditto) (bool true)
          | None -> assert_failure "no parents") );
    ( "a traded parent's egg is medium" >:: fun _ ->
      decoded
        [ ("species", "mr-mime") ]
        (fun p -> assert_that (compatibility S.Medium p) (bool true)) );
    ( "the compatibility option wins over the species' row" >:: fun _ ->
      decoded
        [ ("species", "mr-mime"); ("compatibility", "low") ]
        (fun p -> assert_that (compatibility S.Low p) (bool true)) );
    ( "a plan without species_option ignores the option" >:: fun _ ->
      decoded ~args:{|{"phase": "held", "egg_species": "squirtle"}|}
        [ ("species", "pichu") ]
        (fun p -> assert_that p.species (string "squirtle")) );
    ( "a species not in the table does not decode" >:: fun _ ->
      assert_that (decode [ ("species", "mewtwo") ]) is_error );
    ( "a parent_ivs that is not six IVs does not decode" >:: fun _ ->
      assert_that (decode [ ("parent_ivs", "31/31/31") ]) is_error );
  ]

let baby parent =
  Option.map
    (fun (t : Egg_targets.t) -> t.species)
    (Egg_targets.of_parent parent)

let parent_tests =
  [
    ( "each parent's baby" >:: fun _ ->
      List.iter
        (fun (parent, egg) -> assert_that (baby parent = Some egg) (bool true))
        [
          ("pikachu", "pichu");
          ("clefairy", "cleffa");
          ("jigglypuff", "igglybuff");
          ("electabuzz", "elekid");
          ("eevee", "eevee");
          ("omastar", "omanyte");
          ("hitmonchan", "tyrogue");
          ("hitmonlee", "tyrogue");
          ("mr-mime", "mr-mime");
          ("farfetchd", "farfetchd");
          ("togetic", "togepi");
          ("chansey", "chansey");
          ("kangaskhan", "kangaskhan");
        ] );
    ( "a caught Chansey or Kangaskhan breeds its own species, at low"
    >:: fun _ ->
      List.iter
        (fun parent ->
          decoded
            [ ("parent", parent) ]
            (fun p ->
              assert_that p.species (string parent);
              assert_that (compatibility S.Low p) (bool true)))
        [ "chansey"; "kangaskhan" ] );
    ( "a parent with no egg row has no baby" >:: fun _ ->
      assert_that (baby "ditto" = None) (bool true) );
    ( "the parent option picks its baby" >:: fun _ ->
      decoded
        [ ("parent", "hitmonlee") ]
        (fun p -> assert_that p.species (string "tyrogue")) );
    ( "the species option wins over the parent's" >:: fun _ ->
      decoded
        [ ("parent", "pikachu"); ("species", "cleffa") ]
        (fun p -> assert_that p.species (string "cleffa")) );
    ( "a parent the table lacks does not decode" >:: fun _ ->
      assert_that (decode [ ("parent", "mewtwo") ]) is_error );
    ( "without the ditto option its row is first, as with daycare" >:: fun _ ->
      let rows ditto =
        match decode (("parent_ivs", "1/2/3/4/5/6") :: ditto) with
        | Ok p -> parents p
        | Error _ -> assert_failure "does not decode"
      in
      assert_that (rows [] = rows [ ("ditto", "daycare") ]) (bool true);
      assert_that (rows [] = rows [ ("ditto", "party") ]) (bool false) );
    ( "a ditto that is no place does not decode" >:: fun _ ->
      assert_that (decode [ ("ditto", "box") ]) is_error );
    ( "ditto=daycare puts the Ditto's row first" >:: fun _ ->
      decoded
        [
          ("parent", "pikachu");
          ("parent_ivs", "1/2/3/4/5/6");
          ("ditto", "daycare");
        ]
        (fun p ->
          match parents p with
          | Some { parent_a; parent_b } ->
              assert_that (parent_a = ditto && parent_b = pikachu) (bool true)
          | None -> assert_failure "no parents") );
    ( "the Blastoise rows swap with ditto=back" >:: fun _ ->
      decoded
        [ ("ditto", "back") ]
        (fun p ->
          match parents p with
          | Some { parent_a; _ } -> assert_that (parent_a = ditto) (bool true)
          | None -> assert_failure "no parents") );
  ]

(* The in-game trade's Farfetch'd: pret's 20, 25, 21, 24, 15, 20, its Speed
   fourth. *)
let farfetchd : Frlg_rng.Pokemon_generation.ivs =
  { hp = 20; attack = 25; defense = 21; spatk = 15; spdef = 20; speed = 24 }

let trade_iv_tests =
  [
    ( "an in-game trade's parent has its IVs without parent_ivs" >:: fun _ ->
      decoded
        [ ("parent", "farfetchd") ]
        (fun p ->
          assert_that
            (parents p = Some { parent_a = ditto; parent_b = farfetchd })
            (bool true)) );
    ( "every trade's IVs read" >:: fun _ ->
      List.iter
        (fun parent ->
          decoded
            [ ("parent", parent) ]
            (fun p -> assert_that (Option.is_some (parents p)) (bool true)))
        [ "mr-mime"; "farfetchd"; "lickitung"; "jynx" ] );
    ( "parent_ivs wins over the trade's" >:: fun _ ->
      decoded
        [ ("parent", "farfetchd"); ("parent_ivs", "1/2/3/4/5/6") ]
        (fun p ->
          assert_that
            (parents p = Some { parent_a = ditto; parent_b = pikachu })
            (bool true)) );
    ( "a parent at low compatibility is not the trade's" >:: fun _ ->
      decoded
        [ ("parent", "lickitung"); ("compatibility", "low") ]
        (fun p -> assert_that (Option.is_none (parents p)) (bool true)) );
    ( "a link trade's parent keeps free stats" >:: fun _ ->
      decoded
        [ ("parent", "ivysaur") ]
        (fun p -> assert_that (Option.is_none (parents p)) (bool true)) );
  ]

let held_pin_tests =
  [
    ( "held_seed and held_advance pin the held frame" >:: fun _ ->
      decoded
        [ ("held_seed", "A91A"); ("held_advance", "594") ]
        (fun p ->
          assert_that (p.held_seed = Some 0xA91A) (bool true);
          assert_that (fst p.held_advances) (int 594);
          assert_that (snd p.held_advances) (int 594)) );
    ( "a held_seed that is not hex does not decode" >:: fun _ ->
      assert_that (decode [ ("held_seed", "nope") ]) is_error );
  ]

let unique l = List.length (List.sort_uniq compare l) = List.length l

let table_tests =
  [
    ( "the plans' own egg is first" >:: fun _ ->
      assert_that (List.hd Egg_targets.ids) (string "squirtle") );
    ( "each egg is listed once" >:: fun _ ->
      assert_that (unique Egg_targets.ids) (bool true) );
    ( "every other parent names an egg in the table" >:: fun _ ->
      assert_that
        (List.for_all
           (fun p -> Egg_targets.of_parent p <> None)
           Egg_targets.parent_ids)
        (bool true) );
    ( "every egg and parent has base stats, which the egg search needs"
    >:: fun _ ->
      let db = Result.get_ok (Frlg_rng.Base_stats.load ()) in
      let missing =
        List.concat_map
          (fun (t : Egg_targets.t) -> [ t.species; t.parent ])
          Egg_targets.all
        |> List.filter (fun s -> Frlg_rng.Base_stats.find db s = None)
      in
      assert_that (String.concat ", " missing) (string "") );
    ( "every stage of a link-traded line gives its egg, at medium" >:: fun _ ->
      List.iter
        (fun (parent, egg) ->
          assert_that
            (match Egg_targets.of_parent parent with
            | Some t -> t.species = egg && t.compatibility = S.Medium
            | None -> false)
            (bool true))
        [
          ("ivysaur", "bulbasaur");
          ("venusaur", "bulbasaur");
          ("charmander", "charmander");
          ("charmeleon", "charmander");
          ("charizard", "charmander");
          ("magmar", "magby");
          ("azumarill", "azurill");
          ("kabutops", "kabuto");
        ] );
    ( "a parent_ivs text reads in stat order" >:: fun _ ->
      assert_that
        (Egg_run_options.parse_ivs "1/2/3/4/5/6" = Ok pikachu)
        (bool true) );
    ( "the description names parent and compatibility" >:: fun _ ->
      match Egg_targets.find "pichu" with
      | Some t ->
          assert_that (Egg_targets.describe t)
            (string "pichu (pikachu + ditto, low)")
      | None -> assert_failure "no pichu" );
  ]

(* 03 aims at the held frame 02 saved for its species (Egg_held_commit),
   unless the run pins one. *)
let saved : Frlg_rng.Egg_held_commit.t =
  {
    species = "pichu";
    seed = 0x2EC0;
    advance = 599;
    verified = true;
    aim = Single;
  }

let pickup_args =
  {|{"phase": "pickup", "compatibility": "low", "egg_species": "squirtle",
     "species_option": "species"}|}

let with_commit ?(args = pickup_args) ?(c = saved) pairs =
  match decode ~args pairs with
  | Error _ -> assert_failure "does not decode"
  | Ok p -> Egg_held_handoff.with_held_commit ~options:(options pairs) p c

let commit_tests =
  [
    ( "the pickup aims at 02's saved frame" >:: fun _ ->
      match with_commit [ ("species", "pichu") ] with
      | Some p ->
          assert_that
            (p.held_seed = Some 0x2EC0 && p.held_advances = (599, 599))
            (bool true)
      | None -> assert_failure "not aimed" );
    ( "another species' frame is not taken" >:: fun _ ->
      assert_that (with_commit [] = None) (bool true) );
    ( "a run's held_seed wins" >:: fun _ ->
      assert_that
        (with_commit [ ("species", "pichu"); ("held_seed", "A91A") ] = None)
        (bool true) );
    ( "a run's held_advance wins" >:: fun _ ->
      assert_that
        (with_commit [ ("species", "pichu"); ("held_advance", "600") ] = None)
        (bool true) );
    ( "a verified frame is not judged by the pickup's eggs" >:: fun _ ->
      match with_commit [ ("species", "pichu") ] with
      | Some p -> assert_that p.held_unverified (bool false)
      | None -> assert_failure "not aimed" );
    ( "an unverified frame is" >:: fun _ ->
      let c = { saved with verified = false } in
      match with_commit ~c [ ("species", "pichu") ] with
      | Some p -> assert_that p.held_unverified (bool true)
      | None -> assert_failure "not aimed" );
    ( "the held phase does not take it" >:: fun _ ->
      assert_that
        (with_commit ~args:held_args [ ("species", "pichu") ] = None)
        (bool true) );
  ]

(* held_save and held_check: what the held phase does on the commit rule. *)
let commit_option_tests =
  let gives name want pairs =
    name >:: fun _ ->
    match decode ~args:held_args pairs with
    | Ok p -> assert_that (p.held_commit = want) (bool true)
    | Error _ -> assert_failure "does not decode"
  in
  [
    gives "by default the save ends the held phase" Egg_held_phase.Save [];
    gives "held_check yes hatches a test egg" Egg_held_phase.Save_and_check
      [ ("held_check", "yes") ];
    gives "held_check no is the default" Egg_held_phase.Save
      [ ("held_check", "no") ];
    gives "held_save no only logs" Egg_held_phase.Log_only
      [ ("held_save", "no") ];
    gives "held_save no wins over held_check" Egg_held_phase.Log_only
      [ ("held_save", "no"); ("held_check", "yes") ];
    ( "held_check takes only yes or no" >:: fun _ ->
      assert_that
        (Result.is_error (decode ~args:held_args [ ("held_check", "maybe") ]))
        (bool true) );
  ]

let suite =
  "egg_run_options"
  >::: [
         "species" >::: species_tests;
         "parent" >::: parent_tests;
         "trade IVs" >::: trade_iv_tests;
         "held pin" >::: held_pin_tests;
         "table" >::: table_tests;
         "held commit" >::: commit_tests;
         "commit option" >::: commit_option_tests;
       ]

let () = run_test_tt_main suite
