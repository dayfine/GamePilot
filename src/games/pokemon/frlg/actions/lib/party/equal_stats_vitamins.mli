(** How many Protein and Iron make a Pokémon's Attack equal its Defense at a
    level, from the IVs its read stats still allow ({!Frlg_rng.Stat_iv_ranges}).
    A vitamin adds 10 EVs to its stat, up to 100 (pret pokefirered
    src/pokemon.c, [EV_ITEM_RAISE_LIMIT]); the Pokémon has no other EVs. Pure;
    GamePilot's own. *)

type range = Frlg_rng.Stat_iv_ranges.range
(** The IVs a stat's readings allow. *)

val max_of_one : int
(** 10: the vitamins of one kind the game lets a Pokémon take. *)

type feed = { protein : int; iron : int }
(** Vitamins given: Protein for Attack, Iron for Defense. *)

val none : feed
(** No vitamin. *)

(** What the IVs left allow. *)
type plan =
  | Feed of feed
      (** The fewest vitamins that make the stats equal for every IV pair left.
      *)
  | Never_equal  (** For no IV pair left do vitamins make the stats equal. *)
  | Ivs_unsure
      (** Some IV pair left can be made equal, but no one feed fits all. *)

val plan :
  base:Frlg_rng.Base_stats.stats ->
  nature:int ->
  level:int ->
  attack:range ->
  defense:range ->
  plan
(** The vitamins to give before the Pokémon reaches [level]. *)

val fits :
  base:Frlg_rng.Base_stats.stats ->
  nature:int ->
  level:int ->
  attack:range ->
  defense:range ->
  feed ->
  Frlg_rng.Base_stats.stats ->
  bool
(** The Attack and Defense read at [level] after the feed are ones some IV pair
    left gives. *)
