(** The IVs a Pokémon's read stats allow: for each stat, the IVs (0 to 31, no
    EVs) that give the read value at its level, nature and base stats
    ({!Base_stats.compute_stats}). A stat grows with its IV, so the IVs that
    give one value are a run [low .. high]. GamePilot's own: the fork narrows by
    whole Pokémon states ({!Rng_miss_search}), never by ranges. *)

type range = { low : int; high : int }
(** The IVs [low] to [high], both included. *)

type t = {
  hp : range option;
  attack : range option;
  defense : range option;
  spatk : range option;
  spdef : range option;
  speed : range option;
}
(** Per stat, its IVs, or [None] when no IV gives the read value (a misread, or
    the wrong nature or level). *)

val max_iv : int
(** 31. *)

val of_stats :
  base:Base_stats.stats -> nature:int -> level:int -> Base_stats.stats -> t
(** The ranges for stats read at [level] with [nature] ([0..24]). *)

val consistent : t -> bool
(** Every stat has at least one IV. *)

val allows : range option -> int -> bool
(** The IV is in the range; [false] for [None]. *)

val format : t -> string
(** One line, in the summary's order (e.g.
    ["HP 12-31, Atk 24-31, Def 10-29, SpA 0-31, SpD 12-31, Spe 14-31"]), a stat
    no IV gives as ["none"]. *)
