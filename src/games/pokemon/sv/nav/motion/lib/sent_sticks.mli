(** The batches of sticks a walk really sent, and what was run of them: a new
    one cuts the last. Times are the daemon's, in ms. GamePilot's own. *)

type moves := Sv_rules.Walk_args.stick_move list

type batch = {
  from_ms : float;  (** when they began *)
  moves : moves;  (** as pressed, a dodge's turn in them *)
}
(** One batch, as it went out. *)

type t
(** The batches, and when something held the player. *)

val none : t
(** Nothing sent. *)

val add : t -> batch -> t
(** With this one from its start on, which is no earlier than the last one's. *)

val began : t -> float option
(** When the first batch with moves in it began. *)

val let_go : t -> at_ms:float -> t
(** Both sticks let go at this time, as when a battle opens. *)

val held : t -> from_ms:float -> to_ms:float -> t
(** What the left stick did in this time did not move the player, as at a rock.
    Told again from the same time on, it takes the place of what was told
    before. *)

val between : t -> from_ms:float -> to_ms:float -> moves
(** What the sticks did in this time, or will do if nothing more is sent; none
    before the first batch, and let go where one ran out. A hold is not in it.
*)

val run_on :
  t ->
  Motion.t ->
  from_ms:float ->
  Goal_walk.pose ->
  to_ms:float ->
  Goal_walk.pose
(** Where they bring the player who was here at [from_ms], by the later time. In
    a hold only the camera turns. The player answers late, so a hold begins and
    ends that much late too; a stick changed just before [from_ms] is taken as
    answered already. *)
