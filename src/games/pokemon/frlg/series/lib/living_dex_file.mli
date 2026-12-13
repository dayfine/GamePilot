(** The living dex of a save, slot by slot: what each living-dex slot
    ({!Frlg_actions.Living_dex_plan.living_dex_slot}: dex #1-#150 in Boxes 8-12,
    the FRLG species past #151 in Boxes 5-7) wants and what its last known
    census holds there. Local run data, one file per save in the FRLG config
    folder ([<config>/dex/<save key>.living-dex.json], {!Census_cache.key}),
    never in the repo; written with every census kept and every pass whose
    deposits are known ({!Census_after_pass}). Format
    ["gamepilot-living-dex/1"]:
    [{"format", "game", "save", "updated_at", "from", "stale_since", "summary":
     {"filled", "waiting", "empty", "other", "slots"}, "slots": [{"box", "pos",
     "species", "there", "shiny", "waits"}]}]. GamePilot's own. *)

type row = {
  box : int;
  pos : int;
  species : string;  (** The species the slot is for. *)
  there : string option;  (** What the census holds there; [None] empty. *)
  shiny : bool option;  (** [None] where no summary star was read. *)
  waits : string option;
      (** ["link trade"]: the slot holds its species' stage before a trade
          evolution (a Machoke in Machamp's slot), not known to be plain. *)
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
(** Writes the save's file from a census's entries, now. *)

val mark_stale : ?dir:string -> Census_cache.save -> (unit, string) result
(** Sets the save's file's [stale_since] to now, when it has a file. *)
