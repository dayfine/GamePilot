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
(** The batches; those too old to matter are forgotten. *)

val none : t
(** Nothing sent. *)

val add : t -> batch -> t
(** With this one from its start on. *)

val let_go : t -> at_ms:float -> t
(** Both sticks let go at this time, as when a battle opens. *)

val between : t -> from_ms:float -> to_ms:float -> moves
(** What the sticks did in this time, or will do if nothing more is sent; none
    before the first batch, and let go where one ran out. *)
