(** The run options that pick a [frlg.egg_rng] egg over its plan's: the egg's
    species ([--options species=pichu], read through the action's
    ["species_option"] as {!Target_option}'s rule), the Day Care's
    [compatibility], the first parent's IVs ([parent_ivs]) and the held frame a
    save holds ([held_seed], [held_advance]).

    GamePilot's own: the fork's
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp] takes all of
    these from its UI, one program run per egg. Here one set of plans serves
    every egg of {!Egg_targets}, and the run's options say which. *)

type choice = {
  species : string;  (** The egg's species slug. *)
  compatibility : Frlg_rng.Egg_search.compatibility;
  parents : Frlg_rng.Egg_search.parents option;
      (** [parent_a] the Pokémon left with the Ditto, [parent_b] the Ditto. *)
  held_seed : int option;  (** The held search's pinned seed. *)
  held_advances : int * int;  (** The held search's [min, max]. *)
}
(** What decides the egg aimed at, beside the trainer IDs and seed table. *)

val parse_ivs : string -> (Frlg_rng.Pokemon_generation.ivs, string) result
(** ["31/26/22/28/29/29"]: HP, Atk, Def, SpA, SpD, Spe, each 0 to 31. *)

val apply :
  options:Run_options.t ->
  where:string ->
  Json_field.obj ->
  choice ->
  (choice, string) result
(** The plan's [choice] with the run's options over it:

    - [species]: with the args' ["species_option"] (a run option's key) given in
      the run, that species, which must be in {!Egg_targets}; otherwise the
      plan's.
    - [compatibility]: the [compatibility] option; else, for a species the run
      picked, its {!Egg_targets} entry's; else the plan's.
    - [parents]: the plan's rows belong to the plan's own species' parents. For
      another species the Ditto's row ([parent_b]) stays and [parent_ivs] gives
      the first parent's; without it, no parents (the egg search leaves
      inherited stats free). [parent_ivs] also replaces the plan's own first
      row.
    - [held_seed] (16-bit hex) and [held_advance] ([[n, n]]): the held frame
      [02-egg-held] committed to, for [03-egg-pickup]. *)

val decode :
  options:Run_options.t ->
  where:string ->
  Json_field.obj ->
  held_advances:int * int ->
  held_seed:int option ->
  (choice, string) result
(** The plan's choice ({!apply} over it): ["egg_species"] (default ["egg"]),
    ["compatibility"] (default low), the parents' rows ({!Egg_parent_ivs}), and
    the held search's pin and range as the plan's other args gave them. *)
