(* The run's options over an egg_rng plan's species (through the args'
   "species_option", else the parent option's baby), compatibility (the
   option, the species' row, the plan's), parents (the plan's rows for its own
   species; for another the Ditto's with parent_ivs' or the species' row's, else
   none) and held pin
   (held_seed, held_advance: 02's commit for 03). *)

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
let ( let+ ) r f = Result.map f r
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

(* The parent option's egg ([Egg_targets.of_parent]). *)
let of_parent ~where parent =
  match Egg_targets.of_parent parent with
  | Some t -> Ok (Some t)
  | None ->
      Error
        (Printf.sprintf "%sparent is %s, not one of %s" where parent
           (String.concat ", " Egg_targets.parent_ids))

(* The species the run picks through the args' "species_option", if any, else
   the egg of the run's parent option. *)
let picked ~options ~where args =
  let* key = J.string_opt ~where "species_option" args in
  match
    ( Option.bind key (Run_options.find options),
      Run_options.find options "parent" )
  with
  | Some species, _ -> resolve ~where species
  | None, Some parent when key <> None -> of_parent ~where parent
  | None, _ -> Ok None

(* The Ditto left at the Day Care before the parent is her first row
   (pret ShiftDaycareSlots), so the parent's row is the second. *)
let ordered ~options (p : S.parents) =
  let+ ditto = Egg_targets.ditto_of_options options in
  match ditto with
  | Daycare | Back -> { S.parent_a = p.parent_b; parent_b = p.parent_a }
  | Party -> p

let compatibility ~options (picked : Egg_targets.t option) plan =
  match (Run_options.find options "compatibility", picked) with
  | Some name, _ -> S.compatibility_of_name name
  | None, Some t -> Ok t.compatibility
  | None, None -> Ok plan

(* The IVs the egg's row gives its parent, for a run at the row's
   compatibility: at another the parent is not the in-game trade's. *)
let row_ivs compatibility = function
  | Some (t : Egg_targets.t) when t.compatibility = compatibility ->
      t.parent_ivs
  | _ -> None

(* The first parent's row from parent_ivs, else [row_ivs]; the Ditto's is the
   plan's. *)
let parents ~options ~own ~row_ivs (plan : S.parents option) =
  let* given =
    match
      Option.fold ~none:row_ivs ~some:Option.some
        (Run_options.find options "parent_ivs")
    with
    | None -> Ok None
    | Some text -> Result.map Option.some (parse_ivs text)
  in
  let ordered p = Result.map Option.some (ordered ~options p) in
  match (given, plan) with
  | Some parent_a, Some p -> ordered { p with S.parent_a }
  | None, Some p when own -> ordered p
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
  let row_ivs = row_ivs compatibility picked in
  let* parents = parents ~options ~own ~row_ivs plan.parents in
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
    (S.compatibility_of_name (Option.value ~default:"low" name))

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
