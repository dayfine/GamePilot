(** Points placed from the player's feet. Lengths are as in {!Seen_points}.
    GamePilot's own. *)

type point = {
  right : float;
  ahead : float;  (** the way the camera looks *)
  rise : float;  (** over the feet *)
}
(** A point of the scene. *)

type camera = {
  behind : float;  (** the player *)
  height : float;  (** over the feet *)
}
(** Where the camera stands. *)

val of_seen : camera_at:(float -> camera) -> Seen_points.t -> point list option
(** [camera_at] tells its place by its tilt in degrees, down positive; [None]
    when the ground beside the feet does not lie where it says, when few points
    agree, or when the camera looks more than 14 degrees up. *)
