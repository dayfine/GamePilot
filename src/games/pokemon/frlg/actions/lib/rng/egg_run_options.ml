(* The run's options over an egg_rng plan's species, compatibility, parents
   and held pin. The species comes through the args' "species_option" (a run
   option's key), as Target_option's rule. Compatibility: the option, else the
   picked species' table row, else the plan's. Parents: the plan's rows belong
   to its own species; for another, the Ditto's row (parent_b) stays and
   parent_ivs gives parent_a, else no parents (inherited stats free).
   held_seed (hex) and held_advance ([n, n]) pin 02's commit for 03. *)

module J = Json_field
module G = Frlg_rng.Pokemon_generation
module S = Frlg_rng.Egg_search

type choice = {
  species : string;
  compatibility : S.compatibility;
  parents : S.parents option;
  held_seed : int option;
  held_advances : int * int;
}

let ( let* ) = Result.bind
let max_iv = 31
let seed_mask = 0xffff

let iv text =
  match int_of_string_opt (String.trim text) with
  | Some v when 0 <= v && v <= max_iv -> Some v
  | _ -> None

let parse_ivs text =
  let bad =
    Error
      (Printf.sprintf
         "parent_ivs is %s, not HP/Atk/Def/SpA/SpD/Spe, each 0 to 31" text)
  in
  match List.map iv (String.split_on_char '/' text) with
  | [ Some hp; Some attack; Some defense; Some spatk; Some spdef; Some speed ]
    ->
      Ok { G.hp; attack; defense; spatk; spdef; speed }
  | _ -> bad

let resolve ~where species =
  Target_option.resolve ~ids:Egg_targets.ids ~find:Egg_targets.find species
  |> Result.map Option.some
  |> Result.map_error (( ^ ) where)

(* The species the run picks through the args' "species_option", if any. *)
let picked ~options ~where args =
  let* key = J.string_opt ~where "species_option" args in
  match Option.bind key (Run_options.find options) with
  | None -> Ok None
  | Some species -> resolve ~where species

let compatibility ~options (picked : Egg_targets.t option) plan =
  match (Run_options.find options "compatibility", picked) with
  | Some name, _ -> Egg_targets.compatibility_of_name name
  | None, Some t -> Ok t.compatibility
  | None, None -> Ok plan

(* The first parent's row from parent_ivs; the Ditto's is the plan's. *)
let parents ~options ~own (plan : S.parents option) =
  let* given =
    match Run_options.find options "parent_ivs" with
    | None -> Ok None
    | Some text -> Result.map Option.some (parse_ivs text)
  in
  match (given, plan) with
  | Some parent_a, Some p -> Ok (Some { p with S.parent_a })
  | None, Some _ when own -> Ok plan
  | _ -> Ok None

let held_seed ~options plan =
  match Run_options.find options "held_seed" with
  | None -> Ok plan
  | Some t -> (
      match int_of_string_opt ("0x" ^ String.trim t) with
      | Some seed when seed >= 0 && seed <= seed_mask -> Ok (Some seed)
      | _ -> Error (Printf.sprintf "held_seed is %s, not a 16-bit hex seed" t))

let held_advances ~options plan =
  Option.fold ~none:plan
    ~some:(fun n -> (n, n))
    (Run_options.int options "held_advance")

let apply ~options ~where args (plan : choice) =
  let* picked = picked ~options ~where args in
  let species =
    Option.fold ~none:plan.species
      ~some:(fun (t : Egg_targets.t) -> t.species)
      picked
  in
  let fail e = J.error "%s%s" where e in
  let ( let* ) r f = match r with Ok v -> f v | Error e -> fail e in
  let* compatibility = compatibility ~options picked plan.compatibility in
  let own = species = plan.species in
  let* parents = parents ~options ~own plan.parents in
  let* held_seed = held_seed ~options plan.held_seed in
  Ok
    {
      species;
      compatibility;
      parents;
      held_seed;
      held_advances = held_advances ~options plan.held_advances;
    }

let plan_compatibility ~where args =
  let* name = J.string_opt ~where "compatibility" args in
  Result.map_error (( ^ ) where)
    (Egg_targets.compatibility_of_name (Option.value ~default:"low" name))

let decode ~options ~where args ~held_advances ~held_seed =
  let* species = J.string_opt ~where "egg_species" args in
  let* compatibility = plan_compatibility ~where args in
  let* parents = Egg_parent_ivs.decode ~where args in
  apply ~options ~where args
    {
      species = Option.value ~default:"egg" species;
      compatibility;
      parents;
      held_seed;
      held_advances;
    }
