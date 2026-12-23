(* The held search on the four eggs a console run hatched from the in-game
   trade's Farfetch'd and the save's Ditto (2026-12-22, read from its frames):
   what knowing the parents' IVs leaves of it. *)

open OUnit2
open Matchers
open Frlg_actions
module EM = Frlg_rng.Egg_miss_search
module MS = Frlg_rng.Rng_miss_search
module S = Frlg_rng.Egg_search

type egg = {
  seed : int;
  nature : int;
  gender : MS.gender;
  estimate : int;  (** The pickup advance estimated from the elapsed time. *)
  levels : (int * MS.stats) list;  (** Stats read at some of the levels. *)
}

let stats hp atk def spa spd spe : MS.stats = { hp; atk; def; spa; spd; spe }
let hasty = 11
let jolly = 13
let bashful = 18

let jolly_egg =
  {
    seed = 0x7899;
    nature = jolly;
    gender = Female;
    estimate = 19453;
    levels =
      [
        (5, stats 20 11 11 9 11 12);
        (8, stats 26 15 15 13 15 15);
        (10, stats 30 18 18 16 17 18);
        (13, stats 36 22 22 19 21 22);
        (15, stats 40 25 25 21 24 25);
      ];
  }

let hasty_male_egg =
  {
    seed = 0xE665;
    nature = hasty;
    gender = Male;
    estimate = 21002;
    levels =
      [
        (5, stats 20 11 9 11 11 13);
        (8, stats 26 16 12 15 15 17);
        (10, stats 30 18 14 18 17 20);
        (13, stats 36 22 17 22 21 25);
        (15, stats 40 25 19 25 24 28);
      ];
  }

let hasty_female_egg =
  {
    seed = 0x2EC0;
    nature = hasty;
    gender = Female;
    estimate = 16308;
    levels =
      [
        (5, stats 21 11 9 11 12 13);
        (8, stats 28 15 11 15 17 17);
        (10, stats 33 18 14 17 20 20);
        (13, stats 40 22 17 21 24 25);
        (15, stats 44 25 18 24 27 28);
      ];
  }

let bashful_egg =
  {
    seed = 0x7899;
    nature = bashful;
    gender = Male;
    estimate = 18299;
    levels =
      [
        (5, stats 21 12 11 11 11 11);
        (6, stats 23 13 12 12 12 12);
        (7, stats 25 15 14 13 13 14);
        (8, stats 27 16 15 14 15 15);
        (9, stats 30 17 16 15 16 16);
        (10, stats 32 19 18 17 17 17);
        (13, stats 39 23 22 20 21 21);
        (15, stats 43 26 24 23 24 24);
      ];
  }

(* The run's plan: the Ditto was at the Day Care first. *)
let plan =
  lazy
    (let args =
       {|{"phase": "held", "compatibility": "low", "egg_species": "squirtle",
          "species_option": "species",
          "parent_a_ivs": [31, 26, 22, 28, 29, 29],
          "parent_b_ivs": [25, 5, 4, 13, 3, 25]}|}
       |> Yojson.Safe.from_string |> Json_field.as_object "" |> Result.get_ok
     in
     let options =
       List.fold_left
         (fun o (k, v) -> Run_options.set o k v)
         Run_options.none
         [ ("parent", "farfetchd"); ("ditto", "daycare") ]
     in
     match
       Egg_rng_plan.decode ~options
         ~fallback:{ tid = Some 12345; sid = Some 54321 }
         ~default_frame_model:"switch" args
     with
     | Ok plan -> plan
     | Error _ -> assert_failure "does not decode")

let target_advance = 1896
let held_radius = 128
let pickup_radius = 2048

let search (p : Egg_rng_plan.plan) parents egg =
  let base_stats =
    Option.get
      (Frlg_rng.Base_stats.find
         (Result.get_ok (Frlg_rng.Base_stats.load ()))
         p.species)
  in
  let near target_advance radius : EM.window =
    { seeds = [ egg.seed ]; target_seed = egg.seed; target_advance; radius }
  in
  {
    Egg_calibration_refine.pairs =
      EM.search ~base_stats ~compatibility:p.compatibility ?parents ~tid:p.tid
        ~sid:p.sid
        ~held:(near target_advance held_radius)
        ~pickup:(near egg.estimate pickup_radius);
    indistinguishable = (fun _ -> false);
  }

let observation egg (level, stats) : MS.observation =
  { nature = Some egg.nature; gender = egg.gender; level; stats = Some stats }

(* The held advances that fit the egg at every level. *)
let held_advances parents egg =
  let search = search (Lazy.force plan) parents egg in
  match List.map (observation egg) egg.levels with
  | [] -> []
  | first :: rest ->
      List.fold_left
        (fun pairs obs -> Egg_calibration_refine.narrow search obs pairs)
        (search.pairs first) rest
      |> List.map (fun (h : EM.hit) -> h.held.advance)
      |> List.sort_uniq compare

let reversed (p : S.parents) =
  { S.parent_a = p.parent_b; parent_b = p.parent_a }

let advances =
  equal_to ~printer:(fun l -> String.concat " " (List.map string_of_int l))

let tests (name, egg, fits) =
  [
    ( name ^ ": the held advances both parents' IVs leave" >:: fun _ ->
      let parents = (Lazy.force plan).parents in
      assert_that (held_advances parents egg) (advances fits) );
    ( name ^ ": none with the parents the other way round" >:: fun _ ->
      let parents = Option.map reversed (Lazy.force plan).parents in
      assert_that (held_advances parents egg) (advances []) );
  ]

let suite =
  "egg_trade_parent_ivs"
  >::: List.concat_map tests
         [
           ("7899, Jolly", jolly_egg, [ 1874; 1893 ]);
           ("E665, Hasty", hasty_male_egg, [ 1893 ]);
           ("2EC0, Hasty", hasty_female_egg, [ 1779; 1819; 1892; 1914; 1956 ]);
           ("7899, Bashful", bashful_egg, [ 1895; 1924; 1935; 1954; 1981; 1982 ]);
         ]

let () = run_test_tt_main suite
