(** What a save has toward the living dex requirement ({!Dex_needs}): its
    shinies by species, as its last box census read them. Local run data, one
    file per save in the FRLG config folder
    ([<config>/dex/<save key>.have.json], {!Census_cache.key}), never in the
    repo. Format ["gamepilot-living-dex-have/1"]:
    [{"format", "game", "save", "read_at", "from", "shiny": {species: n},
     "unchecked"}]. GamePilot's own. *)

type t = {
  save : string;  (** {!Census_cache.key}. *)
  read_at : string;  (** When the census was read, UTC ISO 8601. *)
  from : string;  (** The census file it was read from. *)
  shiny : (string * int) list;
      (** Shinies by their own species (a Seadra is a Seadra), sorted. *)
  unchecked : int;  (** Census Pokémon whose summary star was not read. *)
}
(** One save's shinies, as one census read them. *)

val path : ?dir:string -> Census_cache.save -> string
(** The save's file, in [dir] (default [<config>/dex]). *)

val of_entries :
  save:Census_cache.save ->
  read_at:string ->
  from:string ->
  Frlg_actions.Box_census_steps.entry list ->
  t
(** A census's shinies. *)

val utc_now : unit -> string
(** The current time as {!t.read_at} holds it. *)

val to_json : t -> Yojson.Safe.t
(** The file's JSON. *)

val of_json : where:string -> Yojson.Safe.t -> (t, string) result
(** A file's record; a count below 0 is an error. *)

val store : ?dir:string -> Census_cache.save -> t -> (unit, string) result
(** Writes the save's file, its folder made if missing. *)

val load : ?dir:string -> Census_cache.save -> (t option, string) result
(** The save's file; [None] when it has none yet. *)

type short = { species : string; wanted : int; have : int }
(** A requirement line the save has fewer shinies of than it wants. *)

val short : Frlg_actions.Census_ledger.line list -> t -> short list
(** The lines short of their wanted count, in the requirement's order: a shiny
    counts toward its own line, else the line listing it in ["also"]. *)
