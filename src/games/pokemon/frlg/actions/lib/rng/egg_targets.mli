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
          an in-game trade's, whose trainer ID is another. *)
  note : string;  (** What else the egg needs, for the player; [""]: none. *)
}
(** One egg. *)

val all : t list
(** Squirtle first (the plans' own, from Blastoise), then Pichu, Cleffa,
    Igglybuff, Elekid, Wynaut, Eevee, Omanyte, Tyrogue, Mr. Mime, Farfetch'd,
    Togepi, Lickitung and Smoochum. *)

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

val ditto_declared : Run_options.declared
(** The [ditto] option: ["party"], ["daycare"] or ["back"]. *)

val candied_stage : string -> (string * int) option
(** For a level evolution the [deposit_as] option names (["wartortle"]): the egg
    it is candied from and the level (["squirtle"], 16). *)

val deposit_as_declared : Run_options.declared
(** The [deposit_as] option: optional, a stage {!candied_stage} knows. *)

val compatibility_of_name :
  string -> (Frlg_rng.Egg_search.compatibility, string) result
(** ["low"], ["medium"] or ["high"]; [Error] for another word. *)

val compatibility_name : Frlg_rng.Egg_search.compatibility -> string
(** The inverse of {!compatibility_of_name}. *)

val describe : t -> string
(** ["pichu (pikachu + ditto, low)"], with the note after a semicolon when there
    is one. *)
