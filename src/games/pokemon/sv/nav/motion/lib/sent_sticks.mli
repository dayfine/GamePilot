(** The batches of sticks a walk really sent, and what was run of them: a new
    one cuts the last. Times are the daemon's, in ms. GamePilot's own. *)

type moves := Sv_rules.Walk_args.stick_move list

type batch = {
  asked_ms : float;  (** the picture that asked for them *)
  from_ms : float;  (** when they began *)
  moves : moves;  (** as pressed, a dodge's turn in them *)
}
(** One batch, as it went out. *)

type t
(** The batches, when something held the player, and how far the camera was seen
    to turn. *)

val none : t
(** Nothing sent. *)

val add : t -> batch -> t
(** With this one from its start on, which is no earlier than the last one's. *)

val let_go : t -> at_ms:float -> t
(** Both sticks let go at this time, as when a battle opens. A batch still to
    begin then is dropped too. *)

val held : t -> from_ms:float -> to_ms:float -> t
(** What the left stick did in this time did not move the player, as at a rock.
    Told again from the same time on, it takes the place of what was told
    before. *)

val turned : t -> from_ms:float -> to_ms:float -> deg:float -> t
(** The camera was seen to turn so far to the right in this time, whatever the
    right stick did: pressed along a wall it turns less than it is pushed. Told
    in the order of time. *)

val began : t -> float option
(** When the first batch with moves in it began. *)

val asked_by : t -> float -> t
(** Without the batches asked for after this time: what the sticks would have
    done without them. Every hold stays, a later one too: it is of the ground,
    not of the sticks. A turn seen later goes with them. A {!let_go} counts as
    asked for at its own time. *)

val between : t -> from_ms:float -> to_ms:float -> moves
(** What the sticks did in this time, or will do if nothing more is sent; none
    before the first batch, and let go where one ran out. A hold is not in it.
*)

val stick_at : ms:int -> moves -> float * float
(** The left stick so far into the moves; let go once they ran out. *)

val left_until : t -> float -> float * float
(** The left stick held just before this time, a dodge's turn in it: what new
    sticks that begin then take over from. *)

val run_on :
  t ->
  Motion.t ->
  from_ms:float ->
  Goal_walk.pose ->
  to_ms:float ->
  Goal_walk.pose
(** Where they bring the player who was here at [from_ms], by the later time. In
    a hold only the camera turns. Where a turn was seen, the camera turns by it.
    The player answers late, so a hold begins and ends that much late too; a
    stick changed just before [from_ms] is taken as answered already. *)

val stands_within : t -> from_ms:float -> ms:float -> bool
(** Whether both sticks are let go at some time in the next [ms]. The time
    before the first batch or {!let_go} does not count: a walk about to set off
    has not run out of sticks. *)

val stood_until : t -> from_ms:float -> to_ms:float -> float
(** When the left stick was last let go until, as in a battle; [to_ms] when it
    never was. The time before the first batch or {!let_go} does not count. *)
