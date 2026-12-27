(** The moves a walk stands still in after its runs: they are played once its
    line has ended, where nothing leads it back. GamePilot's own. *)

type moves := Sv_rules.Walk_args.stick_move list

type t = private {
  runs_ms : int;  (** how long what is played now lasts, the runs first *)
  stands : moves;  (** what is played once the line has ended *)
  standing : bool;  (** it stands: nothing turns it *)
}
(** A stretch of moves in its two parts. *)

val stands : Sv_rules.Walk_args.stick_move -> bool
(** Whether the left stick is let go. *)

val runs_then_stands : moves -> t * moves
(** The parts of these moves, and those of them it runs first; every one for a
    walk that only stands. *)

val then_waits : moves -> t * moves
(** For a walk that asks its way: it stands after these moves, and still asks,
    for a minute. *)

val after_flee : t -> moves -> left:int -> t * moves
(** {!then_waits} for the last [left] ms of the moves a battle cut; for none of
    them when the walk was standing. Where they do not run for a second before
    they first stand, straight ahead for what is missing, then the stand. *)

val standing_now : t -> t
(** Once its line has ended. *)
