(** Finding the roaming legendary after its timed release: {!encounter} from
    Celio's west by the ferry, {!search} from anywhere outdoors in Kanto; then a
    Fly to Celadon City and a Repel ({!Roamer_travel}), and rounds
    ({!Roamer_round}) through Route 7's east gate into its grass until a battle.
    Ported from [encounter_roamer] in [PokemonFRLG_RngNavigation.cpp]. Unlike
    the fork: a visual shiny check, GamePilot's {!Fly}, the Repel found by name,
    and Route 7's gate in place of a Fly to Pallet Town every fifth turn. *)

type config = {
  fly_slot : int;  (** The party slot of the member that flies, from 1. *)
  repels : string list;
      (** The Repels to use, in order of preference ({!Roamer_repel.choices}):
          the first the bag holds; none for a search with no Repel. *)
  roamer_route :
    (unit -> (int option, Pokemon_engine.Failure.cause) result) option;
      (** The roamer's route read off the Pokédex ({!Roamer_area}), after each
          pass through the gate: Route 7's grass only while it is there, or when
          the route did not read. An [Error] ends the search: the player may not
          be in the overworld. None: the grass every round. *)
}
(** What a run gives the search: who flies and which Repels. *)

val route_species : string list
(** Route 7's wild species, FireRed's and LeafGreen's: the foes that are fled,
    not the roamer. *)

val encounter :
  log:(string -> unit) ->
  config ->
  reading:Frlg_readers.Shiny_encounter_reader.reading option ref ->
  unit ->
  bool
(** From the overworld after the release: true once the roamer's battle (or a
    shiny's) shows, its intro's reading left in [reading]; false when a step
    fails or {!Roamer_round.max_rounds} pass. *)

val flee : log:(string -> unit) -> unit
(** From a wild battle on Route 7: RUN until the battle ends (a roamer that
    flees on its first turn ends it too), checked gone, then the overworld
    settled. Fails as [roamer_not_fled]. Needs the screen facts' probes. *)

val search :
  ?from_fly_spot:bool ->
  log:(string -> unit) ->
  config ->
  reading:Frlg_readers.Shiny_encounter_reader.reading option ref ->
  unit ->
  bool
(** {!encounter} from anywhere outdoors in Kanto: no ferry, the Fly to Celadon
    City first, unless [from_fly_spot] (default false): the player stands on its
    fly spot already. *)

val with_stashed_reading :
  log:(string -> unit) ->
  species:string ->
  reading:Frlg_readers.Shiny_encounter_reader.reading option ref ->
  Wild_rng.game_steps ->
  Wild_rng.game_steps
(** The steps with their visual shiny check answered from [reading] (the intro
    is over once {!encounter} returns), keeping a shiny's frame. *)

val config :
  fly:Fly_args.game_steps ->
  options:Run_options.t ->
  Json_field.obj ->
  (config, Pokemon_engine.Failure.cause) result
(** The Fly slot ({!Fly_args.run_slot}: the run's [--options fly_slot=N], else
    the member [fly] reads knowing FLY) and the Repels for the action's optional
    ["repel"] ({!Roamer_repel.of_args}). *)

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
