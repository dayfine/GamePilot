(** The living dex of a save, slot by slot: what each living-dex slot
    ({!Frlg_actions.Living_dex_plan.living_dex_slot}) is for, what its last
    known census holds there and its {!status}. Local run data, one file per
    save ([<config>/dex/<save key>.living-dex.json]), never in the repo; written
    with every census kept and every pass whose deposits are known
    ({!Census_after_pass}). Format ["gamepilot-living-dex/1"]. GamePilot's own.
*)

(** What a slot holds toward the living dex. *)
type status =
  | Filled
      (** ["filled"]: a shiny of its species, or one a pass stored there not
          known to be plain ({!stored}). *)
  | Waiting
      (** ["waiting"]: its species' stage before a trade ({!row.waits}). *)
  | Borrowed of Living_dex_borrowed.where
      (** ["borrowed"]: the save owns its shiny, kept elsewhere on purpose
          ({!Living_dex_borrowed}); ["where"] says where. *)
  | Empty  (** ["empty"]. *)
  | Other
      (** ["other"]: another species, or one not shiny (or, in a census, not
          read). *)

type row = {
  box : int;
  pos : int;
  species : string;  (** The species the slot is for. *)
  there : string option;
      (** What the last census or pass put there; [None] empty. *)
  shiny : bool option;  (** [None] where no summary star was read. *)
  waits : string option;
      (** ["link trade"]: the slot holds its species' stage before a trade
          evolution (a Machoke in Machamp's slot), not known to be plain. *)
  status : status;
}
(** One living-dex slot: where it is, the species it is for, and what the census
    holds there. *)

type t = {
  save : string;  (** {!Census_cache.key}. *)
  updated_at : string;  (** UTC ISO 8601. *)
  from : string;  (** The census file, or the pass, it was last written from. *)
  stale_since : string option;
      (** When a pass changed the boxes in a way no plan said: the rows are of
          the boxes before it. *)
  rows : row list;  (** Every living-dex slot, by box then position. *)
}
(** One save's living dex, as its last known census shows it. *)

val link_trade : string
(** ["link trade"]: what {!row.waits} names. *)

val trade_steps : Dex_needs.ledger -> (string * string) list
(** Each trade evolution in the living dex requirement's ["evolve"] steps and
    the stage it evolves from: [(into, from)], e.g. [("machamp", "machoke")]. *)

val of_entries :
  ?trades:(string * string) list ->
  ?borrowed:Living_dex_borrowed.t ->
  Frlg_text.Species_names.t ->
  save:Census_cache.save ->
  updated_at:string ->
  from:string ->
  Frlg_actions.Box_census_steps.entry list ->
  t
(** The living dex a census shows; [trades] ({!trade_steps}, default none) mark
    the slots that wait for a trade. *)

type summary = {
  filled : int;  (** A shiny of the slot's species. *)
  waiting : int;  (** Waiting for a trade ({!row.waits}). *)
  borrowed : int;  (** Owned, kept elsewhere; ["owned"] is filled + borrowed. *)
  empty : int;
  other : int;  (** Another species, or one not shiny or not read. *)
  slots : int;
}
(** The rows of a living dex, counted by what they hold. *)

val summary : t -> summary
(** The rows counted. *)

val to_json : t -> Yojson.Safe.t
(** The file's JSON. *)

val path : ?dir:string -> Census_cache.save -> string
(** The save's file, in [dir] (default [<config>/dex]). *)

val store :
  ?dir:string ->
  Census_cache.save ->
  from:string ->
  Frlg_actions.Box_census_steps.entry list ->
  (unit, string) result
(** Writes the save's file from a census's entries, now, with the save's
    borrowed entries ({!Living_dex_borrowed}) settled by the census first. *)

val keep :
  ?dir:string ->
  Census_cache.save ->
  from:string ->
  Frlg_actions.Box_census_steps.entry list ->
  (unit, string) result
(** Writes the save's dex files from a census's entries: what it has
    ({!Dex_have}) and its living dex ({!store}). *)

val of_json : where:string -> Yojson.Safe.t -> (t, string) result
(** A file's living dex ({!to_json}'s inverse); [where] prefixes errors. *)

val load : ?dir:string -> Census_cache.save -> (t option, string) result
(** The save's file, [None] when it has none. *)

val write : ?dir:string -> Census_cache.save -> t -> (unit, string) result
(** Writes the save's file as it is, its folder made if missing. *)

val stored :
  trades:(string * string) list -> row -> string -> bool option -> row
(** [stored ~trades row held shiny]: the row once a pass stored a [held] Pokémon
    in its slot, [shiny] as read. Its own species is {!Filled} unless known
    plain; the stage before a trade evolution ([trades], {!trade_steps}) is
    {!Waiting}; anything else {!Other}. *)

val mark_stale : ?dir:string -> Census_cache.save -> (unit, string) result
(** Sets the save's file's [stale_since] to now, when it has a file. *)
