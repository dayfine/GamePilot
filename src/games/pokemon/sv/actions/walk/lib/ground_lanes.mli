(** Steering by the ground ahead in the map-like view: run where it is grass.
    GamePilot's own: the turn a person makes when the way ahead shows a rock, a
    ledge or a wild Pokémon, and the turn back onto the line once it is clear.

    A turn is in degrees, positive to the right, as {!Wide_berth}'s. *)

val turn :
  Wide_berth.t -> rim:float -> held:float -> Sv_readers.Ground_ahead.t -> float
(** The turn to hold now: 0 with the way ahead clear and the walk on its line; a
    turn back toward the line when that way is clear too; else the smallest
    turn whose way is clear, on the side of the turn [held] now, or with none
    held the side with more grass. With a [rim] (1. on the right, -1. on the
    left) the walk follows it instead, its rock kept one cell to that side. *)
