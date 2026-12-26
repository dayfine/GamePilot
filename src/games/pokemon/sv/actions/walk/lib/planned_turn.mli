(** The turn a frame of a wide-gap walk asks for on a leg that dodges by
    {!Planned_dodge}, and its turn from a rock that holds the player
    ({!Wall_turn}). GamePilot's own. *)

open Dodge_walk

val read :
  watch ->
  leg:Planned_dodge.leg ->
  held:float ->
  t_ms:float ->
  stick:float * float ->
  seen ->
  unit
(** The watch's turn after a frame that was looked at. *)

val keep_to_room : watch -> leg:Planned_dodge.leg -> t_ms:float -> unit
(** The same while the camera swings: a turn held ends with its leg's room. *)

val between_looks :
  setup -> watch -> state:state -> leg:Planned_dodge.leg -> t_ms:float -> unit
(** The same after a frame that was not looked at, which says nothing of Pokémon
    or ground: what was seen last holds. *)

val past_room : watch -> leg:Planned_dodge.leg -> held:float -> bool
(** Whether the turn held now takes the walk past its leg's room. *)

val from_wall :
  setup ->
  watch ->
  start:float ->
  state:state ->
  t_ms:float ->
  stick:float * float ->
  Visual_stall.bands ->
  unit
(** The turn from a rock the player is pressed against, over the walk's own way.
*)
