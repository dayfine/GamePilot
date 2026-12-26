(** How far down the camera of a running walk looks, counted: from where the
    walk begins, by each push of the right stick since, and from level again
    after a battle. Degrees, down positive. Nothing in the picture is asked.
    GamePilot's own. *)

type t
(** The tilt at a time. *)

val usual : float
(** Where the camera of a walk stands whose plan does not lower it. *)

val lowered : float
(** Where a plan leaves the camera that pushes it to its low stop and a little
    back up. *)

val start : tilt:float -> t_ms:float -> t
(** The camera looks this far down at this time. *)

val after_battle : t_ms:float -> t
(** A battle that ended by this time has set the camera level. *)

val counted : t -> Sent_sticks.t -> to_ms:float -> t
(** Moved on by the sticks sent, up to this time; unchanged for an earlier one.
    To be asked at every picture: the sticks sent are soon forgotten. *)

val tilt : t -> float
(** Degrees down. *)

val shown_ms : float -> float
(** The time of the right stick a picture of this time shows. *)
