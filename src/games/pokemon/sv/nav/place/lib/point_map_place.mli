(** Where the player stands on a route's plane, from where the camera stands in
    a map of 3D points ([core.camera_place@1]) whose own place on the plane is
    known. A map's axes and units are {!Wire.Camera_place.camera}'s, its lengths
    seconds of running. GamePilot's own. *)

type stand = {
  player : Sv_motion.Goal_walk.pose;
      (** where the player was and which way the camera looked in the map's
          reference picture *)
  tilt : float;  (** that camera's tilt, degrees, down positive *)
}
(** Where a map lies on the plane. Its reference camera is the map's origin and
    looks along the map's [z]. *)

val camera_behind : tilt:float -> float
(** How far the follow camera is behind the player at this tilt, along the
    ground. *)

val player : stand -> Wire.Camera_place.camera -> Sv_motion.Goal_walk.pose
(** The player's place and the camera's heading, in (-180, 180\], for a camera
    found in the map. *)
