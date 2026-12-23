(** The run options that pick a [frlg.egg_rng] egg over its plan's: species,
    compatibility, the first parent's IVs and the held frame a save holds. The
    fork's [PokemonFRLG_EggRng.cpp] takes these from its UI; here one set of
    plans serves every egg of {!Egg_targets}. *)

type choice = {
  species : string;  (** The egg's species slug. *)
  compatibility : Frlg_rng.Egg_search.compatibility;
  parents : Frlg_rng.Egg_search.parents option;
      (** The Day Care's first row, then its second: the Pokémon left with the
          Ditto, then the Ditto; the other way round when the Ditto was there
          first ([ditto] option [daycare] or [back]). *)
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
(** The plan's [choice] under the run's [species] (or [parent]'s baby),
    [compatibility], [parent_ivs], [ditto], [held_seed] and [held_advance];
    another species keeps the Ditto's row only with [parent_ivs], or with the
    IVs its {!Egg_targets} row gives when the compatibility is the row's. *)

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
