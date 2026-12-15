(** Steering a meadow walk wide of the wild Pokémon in view. GamePilot's own:
    the rule a person follows when crossing Area Zero's meadow by hand, a short
    turn away from a Pokémon on the path and the same turn back once past it.

    Distances are seconds of running; a turn is in degrees, positive to the
    right of where the walk's stick points. *)

type pokemon = {
  ahead : float;  (** along the camera's view from the player *)
  side : float;  (** to the right of it *)
}
(** Where a Pokémon stands on the ground, from the player. *)

val ground_position : Sv_readers.Meadow_pokemon.sighting -> pokemon option
(** Where a sighting stands, by the walking camera (pitched down so the player's
    feet sit four fifths down the frame). [None] at or above the horizon. Good
    to about a tenth within 4 seconds ahead; farther it only orders them. *)

type t
(** How far to the side the walk has been turned off its line so far. *)

val on_line : t
(** A walk that has not turned yet. *)

val off_line : t -> float
(** Seconds of running to the right of the walk's line; negative to the left. *)

val steer : t -> dt_ms:int -> pokemon list -> t * float
(** The turn for the next [dt_ms] and the walk's state after it. With a Pokémon
    within {!berth} of the path ahead: the smallest turn that clears every one,
    away from the nearest. With none: back toward the line, and 0 once on it. *)

val berth : float
(** How wide of a Pokémon the path must pass. *)

val turned : float -> float * float -> float * float
(** The stick turned by this many degrees, clockwise as seen from above. *)
