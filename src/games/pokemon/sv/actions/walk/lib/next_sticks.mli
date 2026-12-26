(** What a wide-gap walk ({!Dodge_sticks}) goes on with when a batch of its
    sticks is stopped or runs out: the rest turned, the run back from a detour,
    or the time left after a battle. GamePilot's own. *)

open Dodge_walk

type moves := Sv_rules.Walk_args.stick_move list

val first : setup -> moves -> state
(** A walk that has not begun. *)

val resumed :
  state -> watch -> deg:float -> tap:Walk_camera_taps.tap option -> state
(** The rest of the same moves by this turn, [tap] laid over them. *)

val tail_ms : setup -> state -> watch -> int option
(** How long a walk off its line still runs to its end point, its moves over. *)

val tail : state -> watch -> ms:int -> state
(** That run, [ms] long. *)

val calm : setup -> moves -> state -> left:int -> state
(** The last [left] ms of the moves from here, with nothing seen. *)

val after_battle : setup -> moves -> state -> now:float -> left:int -> state
(** The same after a battle. *)
