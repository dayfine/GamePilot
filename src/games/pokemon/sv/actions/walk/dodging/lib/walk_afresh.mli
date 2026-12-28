(** A dodging walk that sets out from where the player stands [now], by the
    estimate: at its start, and after a scene or a battle has stopped its
    sticks. The Pokémon, the "!", the dodge and the turn from a rock are not
    known then. GamePilot's own. *)

open Dodge_walk

val first :
  Sv_place.Walk_estimate.t ->
  way:Next_way.t option ->
  Walk_stands.t ->
  Sv_ways.Path_sticks.laid ->
  now:float ->
  state
(** A walk that has not begun, with this stretch to run. The player may stand
    beside its line. *)

val calm :
  Sv_place.Walk_estimate.t -> batch -> state -> now:float -> left:int -> state
(** After a scene with no battle: on along the last [left] ms of the batch's
    moves, on a line that begins where the player stands. The ground beside the
    walk is as it was when the batch began. *)

val after_battle :
  Sv_place.Walk_estimate.t -> batch -> state -> now:float -> left:int -> state
(** The same after a battle, which is counted. The ground beside the walk is
    forgotten, and the next turn waits from [now]. *)

val after_flee :
  Sv_place.Walk_estimate.t ->
  Walk_stands.t ->
  Sv_ways.Path_sticks.laid ->
  state ->
  now:float ->
  state
(** {!after_battle} with this new stretch to run in the place of the moves left,
    as in {!first}: nothing of it is played, nor any of the run past its end. *)
