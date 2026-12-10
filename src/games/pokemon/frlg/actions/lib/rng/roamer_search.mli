(** Finding the roaming legendary after its timed release: from Celio's side in
    One Island's Pokémon Center, the ferry to Vermilion, a Fly to Pallet Town, a
    Repel, and turns at Route 1's edge until a battle, its intro checked for a
    shiny ({!Frlg_readers.Shiny_encounter_detector}) and its name read; a Pidgey
    or Rattata is fled, its Repel renewed.

    Ported from [encounter_roamer], [travel_from_celio_to_kanto],
    [travel_to_route1] and [use_repel] in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngNavigation.cpp], with
    [grass_spin] and the Pokémon Center exit from [PokemonFRLG_Navigation.cpp],
    their holds and waits on the D-pad. Where it differs: the fork's audio shiny
    check is the visual intro check, read before the name as the fork does; the
    Fly is GamePilot's ({!Fly}, by the [fly_slot] member); the Repel is found by
    name ({!Bag_items}) rather than on the bag's second row. *)

type config = {
  fly_slot : int;  (** The party slot of the member that flies, from 1. *)
  repel : string;  (** The Repel's slug: ["repel"], ["super-repel"], ... *)
}
(** What a run gives the search: who flies and which Repel. *)

val default_repel : string
(** ["repel"]. *)

val max_attempts : int
(** 250 turns of 8 s at Route 1's edge, as the fork's. *)

val travel_every : int
(** 5: every fifth turn without a battle flies back to Route 1 first. *)

val route1_species : string list
(** ["pidgey"] and ["rattata"]: the foes that are fled, not the roamer. *)

val encounter :
  log:(string -> unit) ->
  config ->
  reading:Frlg_readers.Shiny_encounter_reader.reading option ref ->
  unit ->
  bool
(** From the overworld after the release: true once the roamer's battle (or a
    shiny's) shows, its intro's reading left in [reading]; false when a step
    fails or {!max_attempts} pass. *)

val with_stashed_reading :
  log:(string -> unit) ->
  species:string ->
  reading:Frlg_readers.Shiny_encounter_reader.reading option ref ->
  Wild_rng.game_steps ->
  Wild_rng.game_steps
(** The steps with their visual shiny check answered from [reading] (the intro
    is over once {!encounter} returns), keeping a shiny's frame. *)

val config :
  options:Run_options.t ->
  Json_field.obj ->
  (config, Pokemon_engine.Failure.cause) result
(** The run's [--options fly_slot=N] (none fails as [fly_slot_unset], which
    repeats) and the action's optional ["repel"] (default {!default_repel}). *)

val live_calibrated_game_steps :
  log:(string -> unit) ->
  ?reset_mode:Rng_reset.mode ->
  ?persistence:Rng_miss_calibration.persistence ->
  config ->
  Static_rng.plan ->
  Frlg_rng.Gift_target.t ->
  Wild_rng.game_steps
(** {!Static_rng.live_calibrated_game_steps} for a roamer's plan, its battle
    found by {!encounter} and its intro's reading reused
    ({!with_stashed_reading}). *)
