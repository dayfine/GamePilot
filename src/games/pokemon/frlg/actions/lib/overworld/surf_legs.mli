(** The ["surf_legs"] game action: a crossing on Surf, already surfing
    ({!Surf}), as legs each held until a wall stops the player
    ({!Frlg_overworld.Water_legs}). The plan writes the legs and declares where
    the last one leaves the player ([declared_after], required). Holding to
    walls makes each leg end on a known tile, however often a wild battle stops
    it; a route from water plans and counts its tiles instead
    ({!Frlg_overworld.Frlg_steps}).

    GamePilot's own: the fork has no Surf crossing, so there is no C++ to lay
    beside it. *)

type leg = Frlg_overworld.Water_legs.leg
(** One hold to a wall: its way and the most tiles it crosses. *)

type game_steps = {
  turn : Grid_geometry.Direction.t -> unit;
      (** A tap that turns the player to face that way without a step. *)
  hold_to_wall : leg -> (unit, Pokemon_engine.Failure.cause) result;
      (** The leg held until a wall stops the player, a wild battle fled on the
          way ({!Frlg_overworld.Water_legs.hold_to_wall}). *)
}
(** What a crossing does in the game. *)

val legs_of_args :
  Json_field.obj -> (leg list, Pokemon_engine.Failure.cause) result
(** The args' ["legs"]: at least one, each ["direction"] (north, east, south,
    west) and ["tiles"], from 1. [bad_args] naming the field otherwise. *)

val cross :
  log:(string -> unit) ->
  game_steps ->
  facing:Grid_geometry.Direction.t option ->
  leg list ->
  (unit, Pokemon_engine.Failure.cause) result
(** Holds the legs in order, each after a turn when the player faces another way
    (or the way is not known), and stops at the first that fails. *)

val checkpoint_game_steps : Checkpoint_state.t -> game_steps
(** The steps on the console, wild battles fled with the run's flee. *)

val run : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The action: the legs crossed from the reckoned facing. Fails as [bad_args]
    (repeats) when the args are bad or the event declares no pose after it. *)
