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
(** A walk that has not turned yet, on a line with no end. *)

val start : length:float -> t
(** A walk that has not turned yet, on a line [length] seconds of running long:
    its detours end at the line's end point. *)

val to_end_ms : t -> float
(** How long the run to the line's end point takes from where the walk is, in
    ms; to the line itself when it has no end. *)

val off_line : t -> float
(** Seconds of running to the right of the walk's line; negative to the left. *)

val seen : t -> pokemon list -> t
(** The walk after a frame's Pokémon: a turn away from one on the path is
    remembered, to be held for a second after the last frame that asked it. *)

val turn : t -> pokemon list -> float
(** The turn to hold now. With a Pokémon within {!berth} of the path ahead: the
    smallest turn that clears every one, to the side a held turn already took or
    else away from the nearest, and never farther off the line than 3 s. With
    none: the held turn, then back toward the line, and 0 on it. *)

val back_ms : t -> float
(** How long the walk back onto the line takes, in ms. *)

val progress : deg:float -> ms:float -> float
(** How far along the line [ms] of running turned by [deg] goes, in ms of
    running straight. *)

val moved : t -> dt_ms:float -> deg:float -> t
(** The walk after running [dt_ms] turned by [deg]. *)

val along : stick:float * float -> pokemon -> pokemon
(** A Pokémon as seen along the stick's direction instead of the camera's: a
    walk's path runs where its stick points. *)

val nearest : pokemon list -> pokemon option
(** The Pokémon nearest the player. *)

val clear_of : pokemon -> float
(** The turn that passes one Pokémon ahead by {!berth}, however near it is: 0
    when the path already does, or when it stands behind. *)

val berth : float
(** How wide of a Pokémon the path must pass. *)

val turned : float -> float * float -> float * float
(** The stick turned by this many degrees, clockwise as seen from above. *)
