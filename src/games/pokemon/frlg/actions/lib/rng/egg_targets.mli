(** The eggs the [frlg.egg_rng] program hatches, by species: the Pokémon left at
    the Four Island Day Care with the save's Ditto to make each, and how well
    the two get along. The run option [species] names one.

    GamePilot's own table, as {!Gift_targets} and {!Static_targets}: the fork's
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp] takes the
    egg's species and [COMPATIBILITY] from its UI. Which species an egg is and
    the compatibility are pret's (pokefirered [src/daycare.c]: a Ditto pair
    makes the other parent's first stage, or its baby; a Ditto and a Pokémon of
    the same trainer ID get along a little, of another trainer's, fairly well).
    Not {!Frlg_rng.Egg_target}, the shiny egg a run is timed for. *)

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

val compatibility_of_name :
  string -> (Frlg_rng.Egg_search.compatibility, string) result
(** ["low"], ["medium"] or ["high"]; [Error] for another word. *)

val compatibility_name : Frlg_rng.Egg_search.compatibility -> string
(** The inverse of {!compatibility_of_name}. *)

val describe : t -> string
(** ["pichu (pikachu + ditto, low)"], with the note after a semicolon when there
    is one. *)
