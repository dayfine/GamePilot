(** The live {!Egg_seed_id.game_steps} and {!Egg_seed_id.search} at the Four
    Island pond, as the fork's egg RNG builds them
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]): the surf
    slots of ["four_island"] (Packages' [EncounterSlotsFR.json]), the target
    seed's table rows {!Egg_seed_id.seed_radius} each side, and the catch's
    Summary from the party's next slot. *)

val pond_location : string
(** ["four_island"]: the pond's slots in the surf table. *)

val ball : string
(** ["ultra-ball"]: the catch's ball (GamePilot's calibration ball). *)

val other_balls : string list
(** Thrown in this order when the bag has no {!ball}; never the Master Ball. *)

val pond_slots : unit -> (Frlg_rng.Wild_encounter.slot array, string) result
(** The pond's surf slots; an error when the table or the location is missing.
*)

val search :
  log:(string -> unit) ->
  Rng_miss_searcher.target ->
  (Egg_seed_id.search, string) result
(** The wild search around the target's seed (the egg's held or pickup seed)
    with the pond's slots, each estimate in place of the target's advance; an
    error when the slots are missing. *)

val make :
  log:(string -> unit) ->
  reset_mode:Rng_reset.mode ->
  walk:Egg_pond_walk.leg list ->
  from_last:int ->
  party:int ->
  started_at:(unit -> float) ->
  Egg_seed_id.game_steps
(** [walk] and Surf, the cycled wait, Sweet Scent by the member [from_last] from
    the end, the catch (a shiny intro handed over), slot [party + 1]'s Summary
    and Rare Candies. [started_at]: the clock as the blind presses ended. *)

val pond_rare_candies : int
(** 5: the Rare Candies one seed ID may use (the fork's option is 0 by default).
*)

val identify :
  log:(string -> unit) ->
  reset_mode:Rng_reset.mode ->
  walk:Egg_pond_walk.leg list ->
  from_last:int ->
  party:int ->
  started_at:(unit -> float) ->
  Frlg_rng.Rng_timings.frame_model ->
  Rng_miss_searcher.target ->
  unit ->
  (Egg_seed_id.outcome, string) result
(** {!Egg_seed_id.run} with {!make} and {!search} around the target's seed, its
    advance the side's, and {!pond_rare_candies}. *)
