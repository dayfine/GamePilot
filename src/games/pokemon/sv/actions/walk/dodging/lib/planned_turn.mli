(** The turn a frame of a dodging walk asks for by {!Sv_avoid.Planned_dodge},
    and its turn from a rock that holds the player ({!Sv_avoid.Wall_turn}). All
    but {!past_room} give the walk after the frame, that turn in its
    [turn.want]. GamePilot's own. *)

open Dodge_walk

val read :
  state ->
  room:Sv_avoid.Free_way.measured ->
  t_ms:float ->
  stick:float * float ->
  Sv_avoid.Things_seen.t ->
  state
(** After a frame that was looked at, by what its picture shows. The ground
    beside the walk is not weighed: {!Dodge_ground.turn} does that, once told of
    the picture's. *)

val keep_to_room :
  state -> room:Sv_avoid.Free_way.measured -> t_ms:float -> state
(** Before the batch's sticks have started: a turn held ends with the walk's
    room. *)

val between_looks :
  state ->
  began_ms:float ->
  room:Sv_avoid.Free_way.measured ->
  t_ms:float ->
  state
(** After a frame that was not looked at, which says nothing of Pokémon or
    ground: what was seen last holds, the ground beside the walk too
    ({!Dodge_ground.turn}). Before [began_ms] it is {!keep_to_room}. *)

val past_room : state -> room:Sv_avoid.Free_way.measured -> bool
(** Whether the turn held now takes the walk past its room. *)

val from_wall :
  Sv_place.Walk_estimate.t ->
  batch ->
  state ->
  t_ms:float ->
  stick:float * float ->
  Sv_avoid.Visual_stall.bands ->
  state
(** The turn from a rock the player is pressed against, in the place of the
    walk's own way but not of a dodge's turn. When it ends, or a dodge or a
    stick let go cuts it short, the walk's line is new: what is left of its
    runs, from where the player is. *)
