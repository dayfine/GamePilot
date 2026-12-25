(** The eggs [frlg.egg_rng] hatches, by species: the Pokémon left with the
    save's Ditto at the Four Island Day Care and how well the two get along
    (pret pokefirered [src/daycare.c]). The run option [species] names one.
    GamePilot's own: the fork's [PokemonFRLG_EggRng.cpp] takes the species and
    [COMPATIBILITY] from its UI. *)

type t = {
  species : string;  (** The egg's species slug, the option's value. *)
  parent : string;
      (** The Pokémon left with the Ditto (the plan's first parent, [A]). *)
  compatibility : Frlg_rng.Egg_search.compatibility;
      (** [Low]: a parent the save caught or was given, as its Ditto; [Medium]:
          one from an in-game or link trade, whose trainer ID is another. *)
  parent_ivs : string option;
      (** The [parent_ivs] option's default: an in-game trade's Pokémon always
          has the same IVs (pret [src/data/ingame_trades.h]). [None] for every
          other parent. *)
  note : string;  (** What else the egg needs, for the player; [""]: none. *)
}
(** One egg. *)

val all : t list
(** Squirtle first (the plans' own, from Blastoise). *)

val ids : string list
(** Every egg's species, in {!all}'s order: the option's values. *)

val species_declared : Run_options.declared
(** The [species] option as [frlg.egg_rng] declares it: optional, one of {!ids}.
*)

val find : string -> t option
(** The egg of this species. *)

val of_parent : string -> t option
(** The egg a parent gives: the row naming it, or Tyrogue's for a Hitmonlee
    ([parent] is then the one given). *)

val parent_ids : string list
(** Every parent {!of_parent} knows, sorted: the [parent] option's values. *)

val parent_declared : Run_options.declared
(** The [parent] option: optional, one of {!parent_ids}. *)

(** Where the Ditto is around an egg. *)
type ditto =
  | Party  (** In the party: left after the parent, taken back with it. *)
  | Daycare  (** Left at the Day Care before, and it stays. *)
  | Back  (** Left there before, taken back to the party with the parent. *)

val ditto_of_options : Run_options.t -> (ditto, string) result
(** The run's [ditto] option; {!Daycare} without it, as in a run of eggs. An
    error for another word. *)

val ditto_declared : Run_options.declared
(** The [ditto] option: ["party"], ["daycare"] or ["back"]. *)

val candied_stage : string -> (string * int) option
(** For a level evolution the [deposit_as] option names (["wartortle"]): the egg
    it is candied from and the level (["squirtle"], 16). *)

val deposit_as_declared : Run_options.declared
(** The [deposit_as] option: optional, a stage {!candied_stage} knows. *)

val describe : t -> string
(** ["pichu (pikachu + ditto, low)"], with the note after a semicolon when there
    is one. *)
