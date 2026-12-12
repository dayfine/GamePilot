(** Finding the roaming legendary after its timed release, on Route 1's edge
    until its battle: {!encounter} starts from Celio's west (the ferry to
    Vermilion City first), {!search} from anywhere outdoors in Kanto. Ported
    from [encounter_roamer] in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngNavigation.cpp]; the
    travels (ferry, Fly to Pallet Town, Repel) are {!Roamer_travel}'s. Unlike
    the fork: a visual intro shiny check (not audio); GamePilot's {!Fly}, its
    cursor tapped from the cell the player flies from (Vermilion City, then
    Route 1) or, for {!search}'s first Fly, homed to the map's corner; the Repel
    found by name ({!Roamer_repel}), and none used when [repels] is empty, where
    the fork always uses one. *)

type config = {
  fly_slot : int;  (** The party slot of the member that flies, from 1. *)
  repels : string list;
      (** The Repels to use, in order of preference ({!Roamer_repel.choices}):
          the first the bag holds; none for a search with no Repel. *)
}
(** What a run gives the search: who flies and which Repels. *)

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

val flee : log:(string -> unit) -> unit
(** From a wild battle on Route 1: RUN until the battle ends (a roamer that
    flees on its first turn ends it too), checked gone, then the overworld
    settled. Fails as [roamer_not_fled]. Needs the screen facts' probes. *)

val search :
  log:(string -> unit) ->
  config ->
  reading:Frlg_readers.Shiny_encounter_reader.reading option ref ->
  unit ->
  bool
(** {!encounter} from anywhere outdoors in Kanto: no ferry, the first turn's Fly
    to Pallet Town first. *)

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
    repeats) and the Repels for the action's optional ["repel"]
    ({!Roamer_repel.of_args}). *)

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
