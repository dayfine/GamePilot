(** One batch of a wide-gap walk's sticks ({!Dodge_sticks}) while it is played:
    when it began, how much of it is left, and what ends it. GamePilot's own. *)

open Dodge_walk

type clock =
  float -> float * watch * state * (t_ms:float -> Dodge_walk.seen -> bool)
(** When the sticks began, what the frames have shown since, the state they
    began in, and the frame's step ({!Dodge_frame.on_frame}). The first call's
    time is when they began. *)

val clock :
  setup ->
  state ->
  hold_ms:int ->
  Sv_rules.Walk_args.stick_move list ->
  Sv_rules.Walk_args.stick_move list ->
  clock
(** For [hold_ms] of these moves, and the same with a tap laid over them. *)

val left_at : state -> start:float -> hold_ms:int -> float -> int
(** The ms of the moves left at this time: a turned walk is less far along its
    line than its clock says. *)

type asked = {
  mutable into_tail : int option;
      (** a planned walk's line ended off it: it runs this many ms more *)
  mutable at_ms : float;  (** the last frame's time *)
}
(** What the frames of a race have asked for. *)

val turn_asked :
  setup ->
  clock:clock ->
  hold_ms:int ->
  asked ->
  t_ms:float ->
  Dodge_walk.seen ->
  bool
(** Whether a frame ends the batch; a walk that stands is never turned. *)

val keeping : setup -> clock:clock -> asked -> (unit -> bool) option
(** For the race of a planned walk: whether the sticks run on past its end. *)
