(** What a wide-gap walk ({!Dodge_sticks}) goes on with when a batch of its
    sticks is stopped or runs out: the rest turned, the run back from a detour,
    or the time left after a battle. GamePilot's own. *)

open Dodge_walk

type moves := Sv_rules.Walk_args.stick_move list

val first : setup -> moves -> state
(** A walk that has not begun. *)

val turned :
  setup -> state -> watch -> start:float -> at_ms:float -> moves -> state
(** The rest of the same moves, by the turn and the tap the frame at [at_ms]
    asked for; a planned walk's old sticks, these moves sent at [start], run on
    until then. *)

val onto_way :
  setup ->
  state ->
  watch ->
  start:float ->
  at_ms:float ->
  turn_due:bool ->
  moves ->
  moves ->
  Way_source.way ->
  state
(** The start of a new stretch of the way at [at_ms], as {!turned} for the
    sticks before it: its runs, and the way they are of. A dodge or a turn from
    a rock under way keeps the way the player runs over the ground. *)

val sent : before:state -> state -> start:float -> moves -> state
(** With these sticks, started now, among those the walk has sent; [before] is
    the state they were asked for in. *)

val keeps_sticks : setup -> watch -> bool
(** Whether the sticks that end here run on until the next ones start: a planned
    walk's turn does not stop the player. *)

val held_on :
  setup ->
  state ->
  watch ->
  start:float ->
  at_ms:float ->
  moves ->
  state ->
  state
(** The next sticks' state, with the old ones, these moves sent at [start],
    running on from [at_ms] if the walk keeps them. *)

val after_run_on : setup -> state -> start:float -> state
(** Where the old sticks have run the walk by the time [start] of the new ones.
*)

val left_after_swap : state -> int -> int
(** Of the ms left at the turn, those left once the old sticks have run on. *)

val moves_left : state -> moves -> hold_ms:int -> moves
(** The last [hold_ms] of the moves, less the camera's turn the old sticks have
    played by then ({!Bend_played}). *)

val fell : setup -> watch -> bool
(** The player has been out of the picture for long; never asked of a planned
    walk. *)

val tail_ms : setup -> state -> watch -> left:int -> int option
(** How long a walk off its line still runs to its end point, its moves over but
    for [left] ms. *)

val tail_due : setup -> state -> watch -> left:int -> bool
(** Whether a planned walk's sticks are to run into that already, no gap between
    them. *)

val tail : state -> watch -> ms:int -> state
(** That run, [ms] long. *)

val onto_stands : setup -> state -> watch -> setup * state
(** The walk where it stands once its line has ended. *)

val calm : setup -> moves -> state -> left:int -> state
(** The last [left] ms of the moves from here, with nothing seen. *)

val after_battle : setup -> moves -> state -> now:float -> left:int -> state
(** The same after a battle. *)

val after_flee : setup -> moves -> state -> cut_ms:float -> now:float -> state
(** The same for a walk that asks its way, with these moves to run: the battle
    let the sticks go at [cut_ms]. *)
