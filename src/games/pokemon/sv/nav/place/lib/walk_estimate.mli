(** Where a walk has the player and its camera, from the sticks sent and what
    corrects them: a place, a tilt or a turn read in pictures, a hold, a flee.
    One value for the whole walk, so that no part of it keeps a count of its
    own. Times are the daemon's, in ms. GamePilot's own. *)

type t
(** The player and the camera, by all that is known so far. *)

val usual_tilt : float
(** How far down the camera of a walk looks whose plan does not lower it. *)

val lowered_tilt : float
(** Where a plan leaves the camera that pushes it to its low stop and a little
    back up. *)

val start :
  Sv_motion.Loop_delays.t ->
  Sv_motion.Motion.t ->
  tilt:float ->
  Sv_motion.Goal_walk.pose ->
  t
(** The player stands here before the first sticks, the camera looking down by
    [tilt], in a loop as late as this: a picture shows the sticks of its
    [picture_lag_ms] earlier. *)

(** {1 What the walk does} *)

val sent : t -> Sv_motion.Sent_sticks.batch -> t
(** This batch went out. *)

val let_go : t -> at_ms:float -> t
(** Both sticks were let go at this time. *)

val held : t -> from_ms:float -> to_ms:float -> t
(** Something held the player in this time, though the sticks pushed. *)

val battle_over : t -> t_ms:float -> t
(** A battle that ended by this time has set the camera level. A tilt read in a
    picture from before it is not believed. *)

(** {1 What the pictures tell} *)

val on_screen : t -> t_ms:float -> t
(** A picture of this time is on screen: the tilt is counted up to what it
    shows. The tilt of later times changes by rounding only. *)

val look : t -> Place_belief.picture -> t * Place_belief.believed option
(** {!Place_belief.look}. *)

val take : t -> Place_belief.picture -> t
(** {!Place_belief.take}. *)

val due : t -> t_ms:float -> Sv_motion.Goal_walk.pose
(** {!Place_belief.due}. *)

val last_verdict : t -> Place_belief.verdict option
(** {!Place_belief.last_verdict}; [None] again once the player is {!set_down}.
*)

val set_down : t -> error:float -> t_ms:float -> Sv_motion.Goal_walk.pose -> t
(** The player is about here from this time on, as after a flee: only a guess,
    [error] off at most. The places doubted before are forgotten. *)

val tilt_read : t -> taken_ms:float -> float -> t
(** The picture of this time shows the camera looking so far down. Told after
    that of a later picture, it changes nothing. *)

val turn_read : t -> from_ms:float -> to_ms:float -> deg:float -> t
(** Between the pictures of these two times the camera turned so far to the
    right, whatever the sticks asked. *)

(** {1 What it all comes to} *)

val delays : t -> Sv_motion.Loop_delays.t
(** How late the walk's loop is. *)

val motion : t -> Sv_motion.Motion.t
(** How sticks move the player and the camera. *)

val sticks : t -> Sv_motion.Sent_sticks.t
(** All that were sent, and the holds and turns told. *)

val at : t -> t_ms:float -> Sv_motion.Goal_walk.pose
(** The player's place and the camera's heading at this time. *)

val reckoned :
  t ->
  asked_ms:float ->
  start_ms:float ->
  now_ms:float ->
  Sv_motion.Goal_walk.pose
(** Where the sticks asked for up to [asked_ms] alone would have had the player
    at [start_ms], on the plane as the estimate knows it at [now_ms]: where a
    stretch of sticks worked out then begins. *)

val tilt : t -> t_ms:float -> float
(** How far down the camera looks at this time; for a time before the last tilt
    read, set by a battle or counted up to ({!on_screen}), that one. *)

val tilted : t -> tilt:float -> from_ms:float -> to_ms:float -> float
(** How far the sticks tilt a camera in this time that looks down by [tilt] at
    its start, down positive. *)

val shown_ms : t -> float -> float
(** The time of the right stick a picture of this time shows. *)

val tilt_known_ms : t -> float
(** When the tilt was last known by more than the sticks: a picture it was read
    in, the end of a battle or the first sticks; 0 before all. *)
