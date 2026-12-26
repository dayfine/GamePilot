(** The batches of sticks a walk really sent, and what was run of them: a new
    one takes the place of the last a moment after it was asked for, and cuts
    it. Times are the daemon's, in ms. GamePilot's own. *)

type moves := Sv_rules.Walk_args.stick_move list

type batch = {
  asked_ms : float;  (** the picture that asked for them *)
  from_ms : float;  (** when they began *)
  moves : moves;  (** as pressed, a dodge's turn in them *)
  turned : bool;  (** the player was turned off the walk's own way, or back *)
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

val asked_by : t -> float -> t
(** Those asked for up to this time: what could be known then. *)

val turned_since : t -> float -> bool
(** Whether one asked for after this time turned the player. *)

val between : t -> from_ms:float -> to_ms:float -> moves
(** What the sticks did in this time, or will do if nothing more is sent; none
    before the first batch, and let go where one ran out. *)

val kept : t -> from_ms:float -> to_ms:float -> float * moves
(** The same for the end of this time that is not forgotten, and when that
    begins. *)

val standing : moves -> moves
(** The same with the left stick let go: a player who is held is not moved by
    it, while the right one turns the camera. *)

val stands_within : t -> from_ms:float -> ms:float -> bool
(** Whether both sticks are let go at some time in the next [ms]. *)

val stood_until : t -> from_ms:float -> to_ms:float -> float
(** When the left stick was last let go until, as in a battle; [to_ms] when it
    never was. *)
