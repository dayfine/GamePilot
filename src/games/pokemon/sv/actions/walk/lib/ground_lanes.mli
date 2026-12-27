(** Steering by the ground ahead in the map-like view: run where it is grass.
    GamePilot's own: the turn a person makes when the way ahead shows a rock, a
    ledge or a wild Pokémon, and the turn back onto the line once it is clear.

    A turn is in degrees, positive to the right, as {!Sv_avoid.Pokemon_dodge}'s.
*)

val turn :
  Sv_avoid.Pokemon_dodge.t ->
  rim:float ->
  held:float ->
  Sv_readers.Ground_ahead.t ->
  float
(** The turn to hold now: none, or back to the line, when that way is clear;
    else the smallest clear turn, on the [held] side or the grassier one. With a
    [rim] (1. right, -1. left) the walk follows it, its rock one cell over. *)
