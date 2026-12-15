(** A Day Care egg's miss search: the held and pickup advances near a timed
    run's targets whose egg hatches into what the Summary shows (nature, gender,
    Lv5 stats; inherited stats free unless the parents' IVs are given).
    GamePilot's own: the fork finds an egg miss by Rare Candies after a pond
    catch, not ported. *)

type window = {
  seeds : int list;  (** The initial seeds searched (the target's first). *)
  target_seed : int;  (** The seed the run aimed at. *)
  target_advance : int;
  radius : int;  (** Advances searched each side of [target_advance]. *)
}
(** One phase's targets and how far around them to search. *)

type hit = {
  held : Rng_state.t;  (** The held step's state ([rng_method] [Any]). *)
  pickup : Rng_state.t;  (** The pickup's state and its method. *)
  egg : Egg_search.egg;
  held_delta : int;  (** [held.advance - target_advance] (positive: late). *)
  pickup_delta : int;  (** Likewise for the pickup. *)
  shiny : Pokemon_generation.shiny_type;  (** The PID for the trainer. *)
}
(** An advance pair whose egg shows the reading. *)

val search :
  base_stats:Base_stats.entry ->
  compatibility:Egg_search.compatibility ->
  ?parents:Egg_search.parents ->
  tid:int ->
  sid:int ->
  held:window ->
  pickup:window ->
  Rng_miss_search.observation ->
  hit list
(** Every held state of [held] that makes an egg, crossed with every pickup
    state of [pickup] in Methods 1 to 4, whose egg shows the observation's
    nature, gender and stats at its level. Nearest first: the target seeds
    before others, then by the sum of both advance distances. *)

val format_hit : hit -> string
(** One line: both seeds and advances, their distances, method, PID, nature, IVs
    and the inherited stats. *)

val report : hit list -> string
(** The nearest hit and how many matched, or that none did. *)
