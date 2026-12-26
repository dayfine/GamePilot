(** Walks one leg of a plan: holds a direction for the leg's tiles while
    watching for whatever can stop the player part-way (a wild battle, a
    message, a trainer), each a {!Leg_interrupt.t} the game supplies and clears;
    then the rest of the leg is walked. Ported from the fork's
    [Pokemon_LegWalker.h]. Each hold and interrupt is added to the tracer's open
    leg, if given; the caller begins and ends the leg there. Progress goes to
    [log] as ["Leg: ..."] lines, worded as the C++ walker's. *)

type t = {
  mover : Grid_geometry.Direction.t -> int -> Wire.command list;
      (** The commands that hold the direction for the time in ms, then let go:
          the D-pad or the stick, as the game moves. *)
  interrupts : Leg_interrupt.t list;
      (** Checked in order on every frame: the first seen is the one cleared. *)
  log : string -> unit;
  tracer : Grid_trace.Leg_tracer.t option;
}
(** How a game walks its legs. *)

exception Interrupted_too_often of string
(** A leg or its end was interrupted more often than allowed. The message names
    the count and the leg. *)

val default_max_interruptions : int
(** 5 *)

val walk_leg :
  ?max_interruptions:int ->
  ?hold_watchers:Watch_along.t list ->
  ?measured:(Grid_trace.Leg_record.Interrupt.t -> int option) ->
  t ->
  Leg_spec.t ->
  Leg_spec.result
(** Walks the leg from a standstill facing its way. [hold_watchers] see every
    hold's frames but stop nothing. [measured]: the open leg's tiles walked once
    an interrupt is cleared ([None]: by its timing). Raises
    {!Interrupted_too_often} past {!default_max_interruptions}. *)

val clear_late_interrupts :
  ?max_interruptions:int ->
  ?settled:(unit -> Effects.measurements -> bool) ->
  t ->
  watch_ms:int ->
  int
(** After a leg: clears the interrupts its last step set off, until a wait of
    [watch_ms] (ended early by a fresh [settled] reader, default never) sees
    none; how many it cleared. Raises {!Interrupted_too_often} past
    [max_interruptions] in a row. *)
