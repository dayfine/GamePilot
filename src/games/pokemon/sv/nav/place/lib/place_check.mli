(** Where point maps ([core.camera_place@1]) put the player together. One map
    can be sure and wrong: over far scenery alone a wrong camera fits as many
    points, with as small a spread, as the right one. So two maps must agree;
    whether the place fits the walk is for {!Place_belief}. Distances are
    seconds of running. GamePilot's own. *)

type reading = {
  place : Sv_motion.Goal_walk.pose;
      (** the player's place on the route's plane *)
  hit : Wire.Camera_place.hit;  (** the camera it comes from *)
}
(** What one map says of a picture. *)

type clear = {
  points : int;  (** fewest points that agree with the camera *)
  rival_share : float;
      (** most first matches of another camera, as a share of this one's *)
  sd : float;  (** largest spread along the ground *)
  angle_sd : float;  (** largest spread of the heading and tilt, degrees *)
}
(** What a clear map's reading must keep to. The spread only refuses: a small
    one says nothing. *)

type near = { apart : float; turned : float  (** degrees *) }
(** How far apart two places may be and still be one. *)

val apart : Sv_motion.Goal_walk.pose -> Sv_motion.Goal_walk.pose -> float
(** The way from one place to the other, whichever way they look. *)

val is_near :
  near -> Sv_motion.Goal_walk.pose -> Sv_motion.Goal_walk.pose -> bool
(** Whether two places are that near, and look the same way. *)

val clear : clear
(** Taken over from [dev/sv/pose_gap.py]; there the rival is held against the
    points that agree. Under 25 points a map alone may fit by chance. A rival
    over 0.6: the picture fits two places. A spread over 0.25 or 1.5 degrees: no
    sure place. *)

val maps_agree : near
(** 0.5: well over the 0.1 to 0.2 between right maps. The 6 degrees are taken
    over from {!as_expected}, not measured. *)

val as_expected : near
(** 0.7 and 6 degrees, from recorded walks: sticks drift less between two
    readings, so one further off is more likely wrong. *)

(** Why a picture gives no place. *)
type unread =
  | Few_clear_maps
      (** fewer than two maps read clearly, and no three faint ones agree *)
  | Maps_disagree
      (** no two clear maps put the player in one place, or as many put them in
          another *)

val tilt : reading list -> float option
(** How far down the camera looks in the picture, degrees: the middle of the
    clear maps' readings if there are two, else of the faint ones' if there are
    three; [None] with fewer. *)

val judge : reading list -> (Sv_motion.Goal_walk.pose, unread) result
(** The place of one picture, by one reading for each map that found a camera:
    the middle of the largest group that agrees, of two clear maps or more.
    Where those give none, of three or more that keep to {!clear} but for their
    points, 15 or more each. *)
