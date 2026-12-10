(** A crossing on Surf, leg by leg: each leg holds one direction until a wall
    stops the player, with FireRed's interrupts watched ({!Walk_interrupts}) and
    a wild battle fled, then the hold taken up again ({!Grid_walker.Leg_walker},
    a leg to a wall). A plan writes the legs and where they end; a leg may run
    out of the water and, still held, walk on until something stops it.
    GamePilot's own: the fork's walker has no Surf legs. *)

open Grid_geometry

type leg = {
  direction : Direction.t;
  tiles : int;  (** The most tiles the leg crosses before its wall. *)
}
(** One leg of a crossing: a direction held until a wall stops the player. *)

val spec : leg -> Grid_walker.Leg_spec.t
(** The leg as the walker holds it: to a wall, timed at a walk (16 frames a
    tile). Surf is no slower, so the hold outlasts the water and still covers a
    walk on after stepping off. *)

val to_string : leg -> string
(** ["south 45"]. *)

val walker :
  delays:Walk_interrupts.delays ->
  flee:(unit -> (unit, Pokemon_engine.Failure.cause) result) ->
  log:(string -> unit) ->
  Grid_walker.Leg_walker.t
(** The walker of a crossing's legs: wild battles (timed back by [delays], the
    run's backend's) fled, messages cleared. *)

val hold_to_wall :
  delays:Walk_interrupts.delays ->
  flee:(unit -> (unit, Pokemon_engine.Failure.cause) result) ->
  log:(string -> unit) ->
  leg ->
  (unit, Pokemon_engine.Failure.cause) result
(** Holds the leg to its wall from a player facing its way, then clears what its
    last steps set off ({!Route_walk.after_wild_leg_watch_ms}). Fails as
    {!Walk_interrupts.watched}. *)
