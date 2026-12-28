(** One frame of a dodging walk ({!Dodge_walk}): the turn it asks for from the
    wild Pokémon in view, a "!", the walkable ground and a rock run into.
    GamePilot's own. *)

open Dodge_walk

type weighed = {
  estimate : Sv_place.Walk_estimate.t;
      (** with the tilt counted up to this frame's picture, and told of a rock
          that holds the player *)
  walk : state;  (** what it knows then; the turn asked for is [turn.want] *)
  turn_due : bool;
      (** whether the turn asked for is due; true for a walk that stands too,
          which is not to be stopped for it *)
}
(** What a frame comes to. *)

val on_frame :
  room:Sv_avoid.Free_way.measured ->
  Sv_place.Walk_estimate.t ->
  batch ->
  state ->
  t_ms:float ->
  Sv_avoid.Seen_on_run.t ->
  weighed
(** A frame of this batch, or one from just before its sticks started. *)

val turn_text : state -> left_ms:int -> at_ms:float -> string
(** The turn asked for at [at_ms], for the log, with how long the batch still
    runs, and the Pokémon believed in and where they stand. *)
