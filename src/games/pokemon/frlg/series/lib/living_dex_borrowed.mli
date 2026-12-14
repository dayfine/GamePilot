(** The shinies a save owns for its living dex but keeps out of their slots on
    purpose: left at a Day Care as egg RNG parents, or held in the party for a
    program. Local run data beside the living dex file
    ([<config>/dex/<save key>.borrowed.json], {!Census_cache.key}), never in the
    repo. Format ["gamepilot-living-dex-borrowed/1"]:
    [{"format", "borrowed": {species: "daycare" | "party"}}]. An entry stays
    until its shiny is seen back in its slot or it is cleared. GamePilot's own.
*)

(** Where a borrowed shiny is. *)
type where = Daycare  (** ["daycare"]. *) | Party  (** ["party"]. *)

type t = (string * where) list
(** Borrowed species and where each is, sorted by species. *)

val where_to_string : where -> string
(** ["daycare"] or ["party"]. *)

val where_of_string : string -> (where, string) result
(** {!where_to_string}'s inverse. *)

val borrow : string -> where -> t -> t
(** The species marked borrowed, there (replacing an earlier entry). *)

val give_back : string -> t -> t
(** The species' entry cleared. *)

val settle :
  filled:(string -> bool) -> Frlg_actions.Box_census_steps.entry list -> t -> t
(** After a census: an entry whose species [filled] (back in its slot) is
    cleared; one whose shiny the census finds in the party is there. *)

val to_json : t -> Yojson.Safe.t
(** The file's JSON. *)

val of_json : where:string -> Yojson.Safe.t -> (t, string) result
(** A file's entries. *)

val path : ?dir:string -> Census_cache.save -> string
(** The save's file, in [dir] (default [<config>/dex]). *)

val load : ?dir:string -> Census_cache.save -> (t, string) result
(** The save's entries; none when it has no file. *)

val store : ?dir:string -> Census_cache.save -> t -> (unit, string) result
(** Writes the save's file, its folder made if missing. *)
