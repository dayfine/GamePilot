(** Where a way worked out now begins: a little ahead, so that its sticks take
    their turn, once no push of the camera is under way, and from where the
    sticks already sent have the player by then. From [lay] in
    [dev/sv/lay_while_walking.py]. *)

type t = {
  at_ms : float;
  pose : Sv_nav.Goal_walk.pose;
  before : float * float;  (** the left stick up to then *)
}
(** The start of a way. *)

val straight_from :
  Sent_sticks.t -> from_ms:float -> to_ms:float -> float option
(** When the sticks sent push the camera no more, from [from_ms] on; [None] when
    they do until [to_ms]. *)

val find :
  Sv_nav.Place_belief.t ->
  Way_source.asked ->
  from_ms:float ->
  until_ms:float ->
  t option
(** The first from [from_ms] on; [None] when the camera turns until [until_ms].
    The count holds the sticks up to the picture asked at. *)
