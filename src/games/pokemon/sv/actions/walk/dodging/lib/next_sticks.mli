(** What a dodging walk goes on with when a batch of its sticks is stopped by a
    turn or a new way, or has run out: the rest of its moves turned, a new
    stretch, the run back from a detour or the stands. GamePilot's own. *)

open Dodge_walk

type moves := Sv_rules.Walk_args.stick_move list

(** {1 The time between two batches} *)

val swap_ms : Sv_place.Walk_estimate.t -> int
(** From a frame to the start of the sticks asked for at it, by the walk's
    delays. The old sticks run on until then. *)

val starts_ms : Sv_place.Walk_estimate.t -> at_ms:float -> float
(** When the sticks asked for at the frame at [at_ms] are taken to start. *)

(** {1 The rest of the same moves} *)

val turned : state -> at_ms:float -> state
(** By the turn asked for at the frame at [at_ms]. *)

val on_as_it_ran : state -> at_ms:float -> state
(** By the turn they had, sent anew at that frame for the camera alone: the next
    turn is not delayed. *)

val held_on : state -> at_ms:float -> state
(** The next sticks, the turn set already, are asked for at that frame, the old
    ones running on until they start; the next turn waits from it. *)

val left_after_swap : Sv_place.Walk_estimate.t -> state -> int -> int
(** Of the ms left at the frame that asked for the sticks, those to send: less
    {!swap_ms}, but no less than that much where so much was left, and all of
    them where less was. All as well when no frame asked for them. *)

val moves_left :
  Sv_place.Walk_estimate.t -> state -> moves -> hold_ms:int -> moves
(** The last [hold_ms] of the moves. Where a frame asked for them, without what
    of their bends would leave the camera facing past where the moves end
    ({!Sv_ways.Camera_bends.without}): the old sticks have turned it. *)

(** {1 A batch starts} *)

val started : Sv_place.Walk_estimate.t -> state -> start:float -> moves -> state
(** What is known, brought on to the time [start] of these, its new sticks: from
    then on the first of them, turned by the walk's turn, is the one held. *)

val sent :
  Sv_place.Walk_estimate.t ->
  state ->
  start:float ->
  moves ->
  Sv_place.Walk_estimate.t
(** The estimate, told that these moves, turned by the walk's turn, start then.
    They count as asked for at the frame that did, or at [start] when none did.
*)

(** {1 A new stretch} *)

val kept_turn : batch -> state -> at_ms:float -> float
(** The turn in the sticks held at [at_ms], degrees right, where {!onto_way}
    turns the new line too, by it or by the one the frame asks for; 0 where it
    leaves the new line unturned whatever the frame asks. *)

val onto_way :
  batch ->
  state ->
  at_ms:float ->
  turn_due:bool ->
  Walk_stands.t ->
  Sv_ways.Path_sticks.laid ->
  state
(** The walk along a new line, asked for at the frame at [at_ms] in this batch.
    What is known on the plane stays. With the stick pushed then, a dodge, a run
    from a "!" or a turn from a rock keeps its way over the ground, or where
    [turn_due] takes the one the frame asks for; else nothing is turned. *)

(** {1 The end of its line} *)

val tail_ms : state -> left:int -> int option
(** How long the walk runs on to its line's end point, [left] ms of its moves to
    go: at most the {!Stretch_progress.t.tail_left}. None if not [off_its_way]
    ({!Batch_turn.t}), if that point lies behind, or if it would run for less
    than {!Stretch_progress.min_tail_ms}, or less than that past [left]. *)

val tail_due : Sv_place.Walk_estimate.t -> state -> left:int -> bool
(** Whether that run is to be asked for already, so that no gap lies between it
    and the moves. Never for a walk that stands. *)

val tail : state -> ms:int -> state
(** That run, [ms] long: straight at the end point, or on by the turn it has
    while it dodges or turns from a rock. *)

val onto_stands : state -> state
(** The stands after its runs: no turn, and nothing is dodged from there. *)
