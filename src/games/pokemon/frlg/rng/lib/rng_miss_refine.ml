(* Port of all_equal, all_indistinguishable / are_indistinguishable from
   PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp. *)

module MS = Rng_miss_search

type generator =
  | Stationary of { roaming : bool }
  | Wild of { slots : Wild_encounter.slot array; super_rod : bool }

type shown = {
  species : string;
  level : int;
  pokemon : Pokemon_generation.result;
}

let state (h : MS.hit) rng_method =
  Rng_state.of_seed ~seed:h.seed ~advance:h.advance rng_method

let wild_methods = [ Rng_state.Method1; Method2; Method4 ]

(* The Pokémon the hit generated that shows [obs]; a wild hit tries each
   method, as the search does. *)
let shown generator ~base_stats obs h =
  let showing species level (p : Pokemon_generation.result) =
    if MS.matches_observation ~base_stats obs p then
      Some { species; level; pokemon = p }
    else None
  in
  match generator with
  | Stationary { roaming } ->
      Pokemon_generation.pokemon_of_state ~roaming (state h Method1)
      |> showing "" obs.level
  | Wild { slots; super_rod } ->
      let shown_by m =
        let e = Wild_encounter.pokemon_of_state (state h m) slots ~super_rod in
        showing e.species e.level e.pokemon
      in
      List.find_map shown_by wild_methods

let refine generator ~base_stats obs hits =
  List.filter (fun h -> Option.is_some (shown generator ~base_stats obs h)) hits

let gender ~(base_stats : Base_stats.entry) (p : Pokemon_generation.result) =
  Base_stats.gender_of_pid ~pid:p.pid
    ~gender_threshold:base_stats.gender_threshold

(* The C++ leaves the ability out too. *)
let same ~base_stats a b =
  a.species = b.species && a.level = b.level
  && a.pokemon.nature = b.pokemon.nature
  && gender ~base_stats a.pokemon = gender ~base_stats b.pokemon
  && a.pokemon.ivs = b.pokemon.ivs

let indistinguishable generator ~base_stats obs hits =
  match List.filter_map (shown generator ~base_stats obs) hits with
  | [] | [ _ ] -> true
  | first :: rest -> List.for_all (same ~base_stats first) rest

let same_state (a : MS.hit) (b : MS.hit) =
  a.seed = b.seed && a.advance = b.advance

let all_equal = function
  | [] | [ _ ] -> true
  | first :: rest -> List.for_all (same_state first) rest

(* GamePilot's own: the stats each shown Pokémon would have at [level]. *)
let stats_at ~(base_stats : Base_stats.entry) level s =
  Base_stats.compute_stats ~base:base_stats.base ~nature:s.pokemon.nature
    ~ivs:s.pokemon.ivs ~level

let separates ~base_stats shown level =
  match List.map (stats_at ~base_stats level) shown with
  | [] | [ _ ] -> false
  | first :: rest -> List.exists (fun s -> s <> first) rest

let first_separating_level generator ~base_stats ~max_level obs hits =
  let shown = List.filter_map (shown generator ~base_stats obs) hits in
  let levels =
    List.init (max 0 (max_level - obs.level)) (fun i -> obs.level + 1 + i)
  in
  List.find_opt (separates ~base_stats shown) levels
