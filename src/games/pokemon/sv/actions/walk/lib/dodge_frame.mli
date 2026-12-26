(** One frame of a wide-gap walk ({!Dodge_sticks}): the turn it asks for from
    the ground ahead, the wild Pokémon in view, a "!" and a followed landmark.
    GamePilot's own. *)

open Dodge_walk

val on_frame :
  setup ->
  watch ->
  start:float ->
  state:state ->
  pose_moves:Sv_rules.Walk_args.stick_move list ->
  Sv_rules.Walk_args.stick_move list ->
  t_ms:float ->
  seen ->
  bool
(** A frame of a batch sent at [start]: [watch] updated, and whether to stop the
    batch for another turn or tap. The walk's pose turns with [pose_moves]'
    right stick: the batch's moves less a steering tap. *)

val turn_text : setup -> watch -> left:int -> at_ms:float -> string
(** The turn the watch asks for, for the log; a planned walk's with the Pokémon
    believed in and where they stand. *)
