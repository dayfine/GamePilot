module R = Frlg_rng
module MS = Frlg_rng.Rng_miss_search

type target = {
  seeds : string;
  seed_shift : int;
  seed : int;
  delay_ms : int;
  advance : int;
}

type encounter =
  | Method1
  | Roamer
  | Wild of { slots : R.Wild_encounter.slot array; super_rod : bool }

type t = {
  species : string;
  encounter : encounter;
  target : target;
  base_stats : R.Base_stats.entry;
  delays : int array;
  seeds : int array;
  target_seed_index : int;
}

let ( let* ) = Result.bind

let load ~species ~encounter (target : target) =
  let* db = R.Base_stats.load () in
  let* base_stats =
    Option.to_result
      ~none:("base stats not found for species " ^ species)
      (R.Base_stats.find db species)
  in
  let* delays, seeds =
    Wild_rng_plan.seed_column_of ~seeds:target.seeds
      ~seed_shift:target.seed_shift
  in
  let* target_seed_index =
    Option.to_result
      ~none:
        (Printf.sprintf "target seed %04X not in %s" target.seed target.seeds)
      (MS.find_seed_index ~delays ~seeds ~seed:target.seed
         ~table_delay_ms:target.delay_ms)
  in
  Ok
    { species; encounter; target; base_stats; delays; seeds; target_seed_index }

(* The fork's RoamingLegendaryRng reads the level as 50, the roamer's; a Rare
   Candy's level-up adds to it. *)
let observed t ~levels_gained (obs : MS.observation) =
  match t.encounter with
  | Roamer ->
      { obs with level = R.Pokemon_generation.roamer_level + levels_gained }
  | Method1 | Wild _ -> obs

let search ?seed_radius ?max_advances_radius t ~advances_radius obs =
  let target_advance = t.target.advance in
  let { base_stats; delays; seeds; target_seed_index; _ } = t in
  match t.encounter with
  | Method1 ->
      MS.search_method1 ~base_stats ~delays ~seeds ~target_seed_index
        ~target_advance ~advances_radius obs
  | Roamer ->
      MS.search_method1 ~roaming:true ~base_stats ~delays ~seeds
        ~target_seed_index ~target_advance ~advances_radius obs
  | Wild { slots; super_rod } ->
      MS.search_wild ~slots ~super_rod ~species:t.species ~base_stats ~delays
        ~seeds ~target_seed_index ~target_advance ?seed_radius ~advances_radius
        ?max_advances_radius obs

let generator t : R.Rng_miss_refine.generator =
  match t.encounter with
  | Method1 -> Stationary { roaming = false }
  | Roamer -> Stationary { roaming = true }
  | Wild { slots; super_rod } -> Wild { slots; super_rod }

let refine t obs hits =
  R.Rng_miss_refine.refine (generator t) ~base_stats:t.base_stats obs hits

let origins t obs hits =
  R.Rng_miss_refine.origins (generator t) ~base_stats:t.base_stats obs hits

let determined t obs hits =
  R.Rng_miss_refine.all_equal hits
  || R.Rng_miss_refine.indistinguishable (generator t) ~base_stats:t.base_stats
       obs hits

(* Gen 3 levels stop at 100. *)
let max_level = 100

let separating_level t ~candies obs hits =
  R.Rng_miss_refine.first_separating_level (generator t)
    ~base_stats:t.base_stats
    ~max_level:(min max_level (obs.MS.level + candies))
    obs hits

let report t hits =
  MS.format_miss_report ~target_seed:t.target.seed
    ~target_delay_ms:t.target.delay_ms ~target_advance:t.target.advance hits

let describe_observation ~species encounter obs =
  let description = MS.format_observation obs in
  match encounter with
  | Method1 | Roamer -> description
  | Wild _ -> species ^ " (" ^ description ^ ")"
