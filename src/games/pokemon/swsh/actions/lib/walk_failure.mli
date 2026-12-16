(** The causes a Sword and Shield screen walk fails with: moved unchanged out of
    {!Screen_walk}. *)

val battle : Engine_run.Failure.cause
(** A battle interrupted the walk. *)

val unknown : Engine_run.Failure.cause
(** The screen read as nothing the walk knows. *)

val early_end : Engine_run.Failure.cause
(** A screen event showed before the last leg. *)

val wrong_endpoint : Engine_rules.Stick_endpoint.t -> Engine_run.Failure.cause
(** The last leg ended on an event other than the walk's. *)

val timed_out : Engine_rules.Stick_endpoint.t -> int -> Engine_run.Failure.cause
(** The walk's event did not show within the last leg's milliseconds. *)

val no_wall : Engine_run.Failure.cause
(** A wall-ending walk ran out of legs without stalling on a wall. *)

val no_legs : Engine_run.Failure.cause
(** The walk has no leg to hold. *)
