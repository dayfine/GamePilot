(** The game's living dex requirement (its lines) held against a box census
    ({!Box_census}): how many shinies of each line the census found, an
    evolution counted toward the line that lists it. And the census file a
    census run keeps. GamePilot's own. *)

type line = {
  species : string;  (** The line's species, as the ledger names it. *)
  wanted : int;  (** How many shinies of it the game wants. *)
  also : string list;
      (** The evolutions counted as this species (a Seadra is a Horsea caught).
          An evolution with a line of its own counts toward that one. *)
}
(** One entry of the ledger. *)

type have = {
  species : string;
  wanted : int;
  shiny : int;  (** Census Pokémon counted as it with the shiny star read. *)
  total : int;  (** Census Pokémon counted as it, shiny or not. *)
}
(** One line against the census. *)

val file_name : string
(** ["census.json"]: the census the series keeps in the run's folder. *)

val census_option : string
(** ["census"]. *)

val census_declared : Run_options.declared
(** The {!census_option} as Dex Collection declares it: [run] (the default) or
    [reuse] ({!Frlg_series.Census_command}). *)

val census_pc_option : string
(** ["census_pc"]. *)

val census_pc_declared : Run_options.declared
(** The {!census_pc_option} as Dex Collection declares it: the PC the census
    runs at, [celadon] (the default) or [four-island] (a save on the Sevii
    Islands: their Fly map has no Kanto town). *)

val game_option : string
(** ["game"]. *)

val game_declared : Run_options.declared
(** The {!game_option} as Dex Collection declares it: the save's game, [firered]
    (the default) or [leafgreen]; the census wants only that game's version
    exclusives ({!Frlg_series.Dex_needs}). *)

val checks : line list -> string -> bool
(** The species is a line's or one of its [also]: the census reads its summary
    for the star. *)

val counted_as : line list -> string -> string
(** The species a census Pokémon of this species counts as: its own line, else
    the line listing it in [also], else itself. *)

val tally : line list -> Box_census_steps.entry list -> have list
(** Each line against the census, in the ledger's order. *)

val shiny_counts :
  line list -> Box_census_steps.entry list -> (string * int) list
(** The shiny census Pokémon by the species they count as ({!counted_as}),
    sorted; a species with none is left out. *)

val unread : Box_census_steps.entry list -> int
(** The census's Pokémon whose species did not read. *)

val unread_text : int -> string
(** ["N unread (...)"]: the line the census and the series print for them. *)

val have_text : have -> string
(** ["horsea: 2 shiny of 2 wanted (2 in all), 0 still needed"]. *)

val line_json : line -> Yojson.Safe.t
(** A line as a census event's ["ledger"] holds it. *)

val lines_of_args : where:string -> Json_field.obj -> (line list, string) result
(** The ["ledger"] of a census event's args ([[]] when left out). *)

val to_census_json : Box_census_steps.entry list -> Yojson.Safe.t
(** The census file: ["gamepilot-box-census/2"], each entry's absolute [box]
    (-1: the party, 1..14: PC boxes), [walked] (-1: the party, 0..13), walk
    [slot], row-major [position], [species] and [shiny] ([null] when not read).
*)

val of_census_json :
  where:string -> Yojson.Safe.t -> (Box_census_steps.entry list, string) result
(** The entries of a census file. *)

val entry_line : Box_census_steps.entry -> string
(** ["Census entry: {...}"]: one census Pokémon as the census logs it. *)

val entries_of_log : string list -> Box_census_steps.entry list
(** The census Pokémon of a run's log lines, in order; other lines are passed.
*)
