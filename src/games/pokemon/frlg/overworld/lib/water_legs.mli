(** A crossing on Surf, leg by leg: each leg holds one direction until a wall
    stops the player, with FireRed's interrupts watched ({!Walk_interrupts}) and
    a wild battle fled, then the hold taken up again ({!Grid_walker.Leg_walker},
    a leg to a wall). A plan writes the legs of a crossing itself and declares
    where it ends; a route from water plans counted tiles instead
    ({!Frlg_steps}). A leg may run out of the water: a hold toward land steps
    the player off and, still held, walks on, until a wall, a ledge faced from
    below or the hold's end stops them.

    GamePilot's own: the fork's walker has no Surf legs, so there is no C++ to
    lay beside it. *)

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

val hold_to_wall :
  flee:(unit -> unit) ->
  log:(string -> unit) ->
  leg ->
  (unit, Pokemon_engine.Failure.cause) result
(** Holds the leg to its wall from a player facing its way, then clears what its
    last steps set off ({!Route_walk.after_wild_leg_watch_ms}). Fails as
    {!Walk_interrupts.watched}. *)
