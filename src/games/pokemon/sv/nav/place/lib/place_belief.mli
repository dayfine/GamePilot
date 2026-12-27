(** Which places read while the player walks to go on from ({!Place_check} says
    what place a picture shows). The sticks sent since the last believed place
    tell where the next is due. One that is not there may still be right: the
    picture is late, something held the player, or the count went wrong. One
    such place proves nothing; more of them that agree do. Distances are seconds
    of running, times the daemon's in ms. GamePilot's own. *)

type sticks = {
  motion : Sv_motion.Motion.t;  (** how they move the player *)
  sent : Sv_motion.Sent_sticks.t;
}
(** The sticks of the walk so far. *)

type t
(** The last place believed, and the places doubted since. *)

val start : ?error:float -> t_ms:float -> Sv_motion.Goal_walk.pose -> t
(** The player is here at this time. [error] is how far off the place may be,
    that of a place read when left out. A place up to 3 off can still be borne
    out, however small [error] is, until one is where it was due or is taken
    ({!take}). *)

val stood : t -> until_ms:float -> t
(** The player stood there until this time: their place is no less sure for the
    wait. *)

val due : sticks -> t -> t_ms:float -> Sv_motion.Goal_walk.pose
(** Where a picture of this time should show the player, if it is as late as the
    last believed one; not late at all after one believed as [Held]. *)

val at : sticks -> t -> t_ms:float -> Sv_motion.Goal_walk.pose
(** Where the sticks sent have the player at this time, however late a picture
    shows it. *)

type picture = {
  taken_ms : float;
  read_ms : float;  (** when its place was known *)
  place : Sv_motion.Goal_walk.pose;
}
(** A picture that shows a place. One that shows none changes nothing. *)

(** Why a place is believed. *)
type why =
  | As_counted
      (** it is where the sticks have the player, or as far from the doubted
          place before it as they moved since *)
  | Held  (** picture after picture shows it, though the sticks ran on *)
  | Count_was_off
      (** the last places moved as the sticks did, all as far beside the count
      *)
  | Taken  (** whatever the sticks say ({!take}) *)

type believed = {
  late_ms : float;
      (** how much later than sent the picture shows the sticks, told by the
          heading it was due to show; for one [Taken], as late as the last *)
  why : why;
}
(** What is made of a picture whose place is believed. *)

val look : sticks -> t -> picture -> t * believed option
(** After this picture; [None] when its place is doubted. The count goes on from
    a believed place: from the picture's time, or for a player who is [Held]
    from [read_ms], as the sticks did not move them until then. *)

val take : sticks -> t -> picture -> t
(** After this picture, believed whatever the sticks say: for the first since a
    {!start} that is known to be further off than a place read. *)

type verdict = {
  picture : picture;
  due : Sv_motion.Goal_walk.pose;
      (** where it was due before the look ({!due}) *)
  believed : believed option;
}
(** One look, and what came of it. *)

val last_verdict : t -> verdict option
(** What {!look} or {!take} made of the last picture, for the log; [None] before
    the first one. *)
