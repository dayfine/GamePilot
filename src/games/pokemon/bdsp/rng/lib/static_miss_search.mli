(** Which advance a static encounter press actually hit, from the caught
    Pokémon's stats: the offsets from the aimed advance whose Pokémon fits the
    Summary reading, the runs of advances that look alike, and the advances
    whose stats tell them apart from their neighbours.

    GamePilot's own (not in the fork), built on
    {!Rng_calibration.consistent_with} (the port of the C++'s starter check),
    which {!Rng_calibration.identify_hit_advance} uses too; that one stops at
    "several advances fit", this one names them.

    Runs of alike advances are real. With guaranteed perfect IVs (three for the
    legendaries) the game rolls which stats get them until it has that many
    different ones. When the first roll of advance [n] comes up again within its
    own rolls, advance [n + 1] (whose rolls start one output later) draws the
    same stats and ends on the same output, so every roll after it (the other
    IVs, ability, gender, nature, size) is the same too: about a third of
    neighbouring advances share nature and stats. Their EC and PID still differ,
    so shininess is decided advance by advance: a shiny advance is one advance,
    never a run. *)

(** Which offset a Summary reading names. *)
type verdict =
  | Hit of int  (** The one offset (hit minus aimed) that fits. *)
  | Ambiguous of int list
      (** Several offsets fit, ascending (usually one run of alike advances). *)
  | No_match  (** Nothing within the radius fits the reading. *)

val offsets :
  Static_encounter.searcher ->
  aimed:int ->
  radius:int ->
  Rng_calibration.observed ->
  int list
(** The offsets in [-radius, radius] (never before advance 0) whose Pokémon is
    {!Rng_calibration.consistent_with} the reading, ascending. *)

val verdict :
  Static_encounter.searcher ->
  aimed:int ->
  radius:int ->
  Rng_calibration.observed ->
  verdict
(** {!offsets} as a {!verdict}. *)

val verdict_to_string : aimed:int -> verdict -> string
(** ["aimed 580, got 581 (+1)"], ["aimed 580, got 579 or 580 (-1..+0)"], or
    ["aimed 580, no advance within the search fits"]. *)

val alike_run :
  Static_encounter.searcher ->
  base_stats:int Static_encounter.per_stat ->
  level:int ->
  radius:int ->
  int ->
  int * int
(** [alike_run searcher ~base_stats ~level ~radius advance]: the first and last
    advance, at most [radius] away, of the run of consecutive advances showing
    the same nature and stats as [advance]. *)

val distinct :
  Static_encounter.searcher ->
  base_stats:int Static_encounter.per_stat ->
  level:int ->
  radius:int ->
  int ->
  bool
(** No other advance within [radius] shows [advance]'s nature and stats: a
    calibration shot aimed there names its miss whatever it is. *)
