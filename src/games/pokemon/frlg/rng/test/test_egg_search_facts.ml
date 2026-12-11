(* Single facts about the egg search, on typed values: a PokeFinder egg, the
   game's inheritance draws picking one stat twice, Any as Method 1, and an
   empty range. The full vectors are in test_egg_search. *)

open OUnit2
open Matchers
open Frlg_rng

type ivs = Pokemon_generation.ivs = {
  hp : int;
  attack : int;
  defense : int;
  spatk : int;
  spdef : int;
  speed : int;
}
[@@deriving show]

type result = Pokemon_generation.result = {
  pid : int;
  gender_value : int;
  nature : int;
  ability : int;
  ivs : ivs;
}
[@@deriving show]

type parent = Egg_search.parent = Parent_a | Parent_b [@@deriving show]

type inheritance = Egg_search.inheritance = {
  hp : parent option;
  attack : parent option;
  defense : parent option;
  spatk : parent option;
  spdef : parent option;
  speed : parent option;
}
[@@deriving show]

let all_31 : ivs =
  { hp = 31; attack = 31; defense = 31; spatk = 31; spdef = 31; speed = 31 }

let parents = { Egg_search.parent_a = all_31; parent_b = all_31 }
let state ?(seed = 0) advance m = Rng_state.of_seed ~seed ~advance m

(* PokeFinder's Nidoran, RS/FRLG normal method: held and pickup seed 0,
   advance 0 each, both parents 31. *)
let pokefinder_egg () =
  Egg_search.generate ~held:(state 0 Any) ~pickup:(state 0 Method1)

let pokefinder_pokemon _ =
  assert_that
    (Egg_search.pokemon_of_egg (pokefinder_egg ()) parents)
    (equal_to ~printer:show_result
       {
         pid = 0x0000e97f;
         gender_value = 0x7f;
         nature = 0;
         ability = 1;
         ivs =
           ({
              hp = 17;
              attack = 19;
              defense = 31;
              spatk = 31;
              spdef = 31;
              speed = 16;
            }
             : ivs);
       })

let pokefinder_inheritance _ =
  assert_that (pokefinder_egg ()).inheritance
    (equal_to ~printer:show_inheritance
       {
         hp = None;
         attack = None;
         defense = Some Parent_a;
         spatk = Some Parent_b;
         spdef = Some Parent_a;
         speed = None;
       })

(* Seed 0, pickup advance 15: the second draw removes the wrong stat, so the
   third picks Defense again and only two stats are inherited. *)
let stat_picked_twice _ =
  assert_that
    (Egg_search.egg_of_pickup (state 15 Method1) ~held_pid_low:1).inheritance
    (equal_to ~printer:show_inheritance
       {
         hp = Some Parent_a;
         attack = None;
         defense = Some Parent_b;
         spatk = None;
         spdef = None;
         speed = None;
       })

let any_is_method1 _ =
  let egg m = (Egg_search.egg_of_pickup (state 7 m) ~held_pid_low:1).ivs in
  assert_that (egg Any) (equal_to ~printer:show_ivs (egg Method1))

let open_filters : Target_search.filters =
  let any : Target_search.iv_range = { low = 0; high = 31 } in
  {
    species = "";
    level = 0;
    gender = None;
    nature = None;
    ability = None;
    ivs =
      {
        hp = any;
        attack = any;
        defense = any;
        spatk = any;
        spdef = any;
        speed = any;
      };
    shiny = None;
    rng_method = Any;
  }

let trainer = { Target_search.gender_threshold = 126; tid_xor_sid = 0 }

let empty_range _ =
  let empty = { Egg_search.seeds = [ 0 ]; min_advance = 5; max_advance = 4 } in
  let every = { empty with min_advance = 0; max_advance = 9 } in
  assert_that
    (List.length
       (Egg_search.search open_filters trainer High parents ~held:every
          ~pickup:empty))
    (equal_to ~printer:string_of_int 0)

let () =
  run_test_tt_main
    ("egg_search"
    >::: [
           "PokeFinder egg: the Pokémon" >:: pokefinder_pokemon;
           "PokeFinder egg: the inheritance" >:: pokefinder_inheritance;
           "a stat picked twice" >:: stat_picked_twice;
           "Any spaces IVs as Method 1" >:: any_is_method1;
           "an empty pickup range has no hits" >:: empty_range;
         ])
