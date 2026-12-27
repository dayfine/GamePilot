(** The batches of sticks a walk really sent, and what was run of them: a new
    one takes the place of the last a moment after it was asked for, and cuts
    it. Times are the daemon's, in ms. GamePilot's own. *)

type moves := Sv_rules.Walk_args.stick_move list

type batch = {
  asked_ms : float;  (** the picture that asked for them *)
  from_ms : float;  (** when they began *)
  moves : moves;  (** as pressed, a dodge's turn in them *)
}
(** One batch, as it went out. *)

type t
(** The batches, and when something held the player. *)

val none : t
(** Nothing sent. *)

val add : t -> batch -> t
(** With this one from its start on. *)

val let_go : t -> at_ms:float -> t
(** Both sticks let go at this time, as when a battle opens. *)

val held : t -> from_ms:float -> to_ms:float -> t
(** The left stick did not move the player in this time, as at a rock. A longer
    hold from the same time on takes the place of the shorter. *)

val began : t -> float option
(** When the first batch began. *)

val asked_by : t -> float -> t
(** Those asked for up to this time: what could be known then. *)

val between : t -> from_ms:float -> to_ms:float -> moves
(** What the sticks did in this time, or will do if nothing more is sent; none
    before the first batch, and let go where one ran out. A hold is not in it.
*)

val stick_at : ms:int -> moves -> float * float
(** The left stick so far into the moves; let go once they ran out. *)

val left_at : t -> float -> float * float
(** The left stick as it is held at this time, a dodge's turn in it. *)

val run_on :
  t ->
  Motion.t ->
  from_ms:float ->
  Goal_walk.pose ->
  to_ms:float ->
  Goal_walk.pose
(** Where they bring the player who was here at [from_ms], by the later time;
    they stand before the first batch, and while held only turn. *)

val stands_within : t -> from_ms:float -> ms:float -> bool
(** Whether both sticks are let go at some time in the next [ms]. *)

val stood_until : t -> from_ms:float -> to_ms:float -> float
(** When the left stick was last let go until, as in a battle; [to_ms] when it
    never was. *)
