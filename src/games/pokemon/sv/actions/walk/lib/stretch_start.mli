(** Where a walk is on a new stretch of its way when the stretch's sticks begin.
    A stretch is worked out ahead, from where the sticks sent by then would have
    the player; since then a dodge may have turned the walk, and its sticks may
    begin sooner or later than reckoned. GamePilot's own. *)

type worked_out = {
  asked_ms : float;  (** by the sticks asked for up to then *)
  start_ms : float;  (** for where those have the player at this time *)
}
(** What a stretch was reckoned from. *)

type t = {
  at : Sv_nav.Recorded_path.point;
      (** seconds of running ahead of the stretch's own start, and right of it
      *)
  turned : float;  (** how much farther right the camera looks, degrees *)
}
(** Where the player and the camera are on the stretch. *)

val as_worked_out : t
(** At its start, as it was laid. *)

val really :
  yaw:Sv_rules.camera_yaw -> Sent_sticks.t -> worked_out -> begin_ms:float -> t
(** By the sticks that were sent up to [begin_ms], when the stretch's begin. *)

val change_of_line : before:float * float -> after:float * float -> float
(** Degrees to add to a turn when the unturned stick changes, so that the way
    run stays the same. *)
