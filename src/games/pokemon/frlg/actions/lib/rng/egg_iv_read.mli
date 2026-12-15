(** A hatched egg's IVs pinned from its stats: each Rare Candy levels it once,
    its Summary is read again, and the IVs every reading allows
    ({!Frlg_rng.Stat_iv_ranges}, no EVs: a hatched egg never battled) are
    intersected until each stat has one IV or the candies run out; the candy and
    the reading again are {!Rng_candy_refinement}'s game steps. GamePilot's own,
    for a Day Care parent whose IVs must be known; nothing is saved, so the next
    reset gives the candies back. *)

module MS := Frlg_rng.Rng_miss_search
module R := Frlg_rng.Stat_iv_ranges

val intersect : R.t -> R.t -> R.t
(** Stat by stat, the IVs both allow; a stat they disagree on (a misread) keeps
    the first's IVs. *)

val pinned : R.t -> bool
(** Every stat has exactly one IV. *)

val run :
  log:(string -> unit) ->
  Rng_candy_refinement.candies ->
  base:Frlg_rng.Base_stats.stats ->
  MS.observation ->
  R.t option
(** From the hatched reading of an egg of species [base]: candies on the
    candies' slot and readings until {!pinned} or [max_rare_candies]; each
    reading is logged with its own IVs and the IVs so far. [None] when the first
    reading has no nature or stats. *)
