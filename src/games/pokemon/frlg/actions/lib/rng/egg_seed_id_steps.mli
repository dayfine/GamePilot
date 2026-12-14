(** The live {!Egg_seed_id.game_steps} and {!Egg_seed_id.search} at the Four
    Island pond, as the fork's [EggRng] builds them
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]): the surf
    slots of ["four_island"] (Packages' [EncounterSlotsFR.json]), the held
    seed's table rows {!Egg_seed_id.seed_radius} each side, and the catch's
    Summary from the party's next slot. *)

val pond_location : string
(** ["four_island"]: the pond's slots in the surf table. *)

val ball : string
(** ["ultra-ball"]: the catch's ball (GamePilot's calibration ball). *)

val search :
  log:(string -> unit) ->
  Egg_rng_plan.plan ->
  target_seed:int ->
  (Egg_seed_id.search, string) result
(** The wild search around [target_seed] (the held seed) with the pond's slots;
    an error when the slots or the seed's table row are missing. *)

val make :
  log:(string -> unit) ->
  reset_mode:Rng_reset.mode ->
  walk:Egg_pond_walk.leg list ->
  from_last:int ->
  party:int ->
  started_at:(unit -> float) ->
  Egg_seed_id.game_steps
(** [walk] and Surf, the cycled wait, Sweet Scent by the member [from_last] from
    the end, the battle (a shiny intro handed over), the catch, and slot
    [party + 1]'s Summary. [started_at]: the clock as the blind presses ended.
*)

val pond_rare_candies : int
(** 5: the Rare Candies one seed ID may use (the fork's [MAX_RARE_CANDIES]
    option, 0 by default there). *)

val identify :
  log:(string -> unit) ->
  reset_mode:Rng_reset.mode ->
  walk:Egg_pond_walk.leg list ->
  from_last:int ->
  party:int ->
  started_at:(unit -> float) ->
  Egg_rng_plan.plan ->
  seed:int ->
  advances:int ->
  unit ->
  (Egg_seed_id.outcome, string) result
(** {!Egg_seed_id.run} with {!make} and {!search} around [seed], the side's
    target [advances], and {!pond_rare_candies}. *)
