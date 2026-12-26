(** The camera's turns in a walk's sticks, when a dodge has put the walk's place
    behind its sticks' clock: a bend the old sticks have begun is not begun
    again by the next ones. GamePilot's own. *)

type moves := Sv_rules.Walk_args.stick_move list

val turning_ms : from_ms:int -> to_ms:int -> moves -> int
(** For how long the right stick is held out between these times from the moves'
    start. *)

val without : ms:int -> moves -> moves
(** The moves with the right stick let go for the first [ms] in which it is held
    out; the left stick and the times stay. *)
