(** Catch-target selection for [frlg.dex_collection] ([--options target=...] and
    [--options species=...]): [everything], [missing-on-dex] and
    [version-exclusive-uncaught] skip species whose shiny count in the save's
    box census ({!Census_command}) has reached their target (the game's living
    dex requirement, {!Dex_needs}). *)

(** Which species checkpoints to run. *)
type mode =
  | Everything  (** All species whose census shiny count is below target. *)
  | Missing_on_dex  (** Missing species: as [Everything], by the census. *)
  | Version_exclusive
      (** The save's own version exclusives: the species of the lines only its
          game has (the ledger's ["only_in"], {!Dex_needs.exclusives}), caught
          there for its living dex and to trade for the other game's. *)
  | Version_exclusive_uncaught
      (** [Version_exclusive] species whose census shiny count is below target.
      *)
  | Specific_list of string list
      (** Only the species named in [--options species=...]. *)

type counts = (string * int) list
(** Sorted per-species shiny counts (the box census): each pair is
    [(slug, count)] with [count > 0]. *)

val of_options : Run_options.t -> (mode option, string) result
(** Parses [target] and [species] from [options]. Returns [Ok None] when the
    program does not declare [target]; returns [Error] when
    [target=specific-list] has no species or when [species] is passed with
    another target mode. *)

type wanted = (string * int) list
(** How many shinies of each species the game wants (its living dex requirement:
    {!Dex_needs.load}); a species not listed wants 1. *)

type exclusives = {
  own : string list;  (** The species only the save's game has. *)
  other : string list;  (** Those only the other game has. *)
}
(** The games' version exclusives ({!Dex_needs.exclusives}). *)

val count_of : counts -> string -> int
(** The census shiny count of [species] ([0] when absent). *)

val required_count : wanted:wanted -> string -> int
(** Target catch count for [species]: its [wanted] count, else 1. *)

val remaining : wanted:wanted -> counts:counts -> ?target:int -> string -> int
(** How many catches of [species] are still needed ([max 0 (target - count)]),
    defaulting [target] to {!required_count}. *)

val should_run :
  wanted:wanted ->
  exclusives:exclusives ->
  mode:mode ->
  counts:counts ->
  string option ->
  bool
(** Whether a checkpoint whose catch target is [species] ([None] for non-catch
    checkpoints such as shopping) should run under [mode] given the census
    [counts]. A species only the [other] game has never runs, under any mode: no
    wild slot or prize of this game gives it. *)

val plan_species : Pokemon_engine.Plan.t -> string option
(** The first [wild_rng], [capture], [gift_rng], or [static_rng] event's
    ["species"] slug in the plan, or [None] if the checkpoint does not catch a
    named species. *)

val prepared_species : Pokemon_engine.Plan.t -> string option
(** The metadata's ["prepares"]: the species whose catch, in the checkpoint
    after it, a checkpoint that catches nothing only sets up (the walk to the
    prize clerk for Pinsir). Such a checkpoint is skipped when only the other
    game has that species. *)

val filter_checkpoints :
  plan_dir:string ->
  wanted:wanted ->
  exclusives:exclusives ->
  mode:mode ->
  counts:counts ->
  string list ->
  (string list * (string * string) list, string) result
(** [(kept, skipped)], [skipped] as [(checkpoint_id, reason)]. A mode that
    counts the census keeps a catch checkpoint once per copy still needed
    ({!remaining}), all at the first checkpoint catching that species. *)
