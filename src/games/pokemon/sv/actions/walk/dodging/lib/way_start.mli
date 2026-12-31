(** Where a way worked out now begins: once no push of the camera is under way,
    and from where the sticks already sent have the player by then. GamePilot's
    own. *)

type t = {
  at_ms : float;
  pose : Sv_motion.Goal_walk.pose;
  before : float * float;  (** the left stick held until then *)
}
(** The start of a way. *)

val limits : Sv_place.Walk_estimate.t -> Sv_motion.Loop_limits.t
(** Those of the loop the walk runs in. *)

val straight_from :
  Sv_motion.Sent_sticks.t -> from_ms:float -> to_ms:float -> float option
(** When no push of the camera is under way, from [from_ms] on, which is not
    before the first stick sent. Pushes without a break between them count as
    one; one after a break is not looked at. [None] when they last until
    [to_ms], when [from_ms] is not before it, or when nothing was sent. *)

val find :
  Sv_place.Walk_estimate.t -> from_ms:float -> until_ms:float -> t option
(** The start at {!straight_from}'s time; [None] with it. *)

val holds :
  Sv_place.Walk_estimate.t -> at_ms:float -> Sv_motion.Goal_walk.pose -> bool
(** Whether the estimate has the player within a quarter second of running of
    this place at that time. Its heading is not compared. *)

val is_begun : Sv_place.Walk_estimate.t -> t_ms:float -> at_ms:float -> bool
(** Whether a way that was to begin at [at_ms] runs at [t_ms] if it was taken at
    all ({!Sv_motion.Loop_limits.t}'s [taken_by_ms]). *)

val leads_elsewhere : Sv_place.Walk_estimate.t -> t_ms:float -> float -> bool
(** Whether this heading is another one than where the sticks sent so far will
    have turned the camera: a stretch given may not have been taken. *)

val runs_out : Sv_place.Walk_estimate.t -> t_ms:float -> bool
(** Whether the sticks sent so far soon let the player stand. *)
