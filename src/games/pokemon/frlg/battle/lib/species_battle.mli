(** Each species' catch rate and types, by the plans' slugs (["ho-oh"]): one
    line [<slug> <catch rate> <type 1> <type 2>] per species (FireRed's is
    written from pret pokefirered's src/data/pokemon/species_info.h by
    [src/games/pokemon/frlg/assets/extract/extract_frlg_species_battle.py]), for
    {!Catch_odds} and {!Move_damage}. Pure: the caller reads the file. *)

type species = {
  catch_rate : int;  (** 3 (Ho-Oh) to 255. *)
  types : string list;  (** One type, or two; lowercase. *)
}
(** One species' data. *)

type t
(** Every species' data, by slug. *)

val path : string
(** ["src/games/pokemon/frlg/assets/species_battle.txt"]. *)

val of_string : string -> (t, string) result
(** Parses the file's text; [#] lines and blank lines left out. [Error] names
    the first line that is not [<slug> <catch rate> <type 1> <type 2>]. *)

val find : t -> string -> species option
(** This slug's data; [None] for a slug the file does not list. *)

val slugs : t -> string list
(** Every species slug in the table, in file order. *)

val embedded : t
(** FireRed's committed species table ([species_battle.txt]), compiled in for
    pure lookups. *)
