(** Whether to believe where point maps ([core.camera_place@1]) put the player.
    One map can be sure and wrong: over far scenery alone a wrong camera fits as
    many points, with as small a spread, as the right one. So two maps must
    agree, and the place must fit what the walk expects. Distances are seconds
    of running. GamePilot's own. *)

type reading = {
  place : Goal_walk.pose;  (** the player's place on the route's plane *)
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
(** What a map's reading must keep to. The spread only refuses: a small one says
    nothing. *)

type near = { apart : float; turned : float  (** degrees *) }
(** How far apart two places may be and still be one. *)

val is_near : near -> Goal_walk.pose -> Goal_walk.pose -> bool
(** Whether two places are that near, and look the same way. *)

val clear : clear
(** Taken over from [dev/sv/pose_gap.py]; there the rival is held against the
    points that agree. 25 points: chance fits stay below. A rival over 0.6: the
    picture fits two places. A spread over 0.25 or 1.5 degrees: no sure place.
*)

type agreeing = { least_points : int; maps : int }
(** So many maps that agree on a place, with so many points each, give it. *)

val clear_maps : agreeing
(** Two, of {!clear}'s points. *)

val faint_maps : agreeing
(** Three, of 15: maps made with another tilt than the camera's find few points
    and are right all the same. On recorded walks no three agreed on a wrong
    place, but pairs of them did. *)

val maps_agree : near
(** 0.5: well over the 0.1 to 0.2 between right maps. The 6 degrees are taken
    over from {!as_expected}, not measured. *)

val as_expected : near
(** 0.7 and 6 degrees, from recorded walks: sticks drift less between two
    readings, so one further off is more likely wrong. Two readings after a flee
    are held to the same limits: borrowed there, not measured. *)

(** What is known of the place before the picture. *)
type expected =
  | Walking of Goal_walk.pose
      (** where the sticks have the player when the picture was taken *)
  | Lost of Goal_walk.pose option
      (** nothing, as after a flee; with the place the picture before this one
          gave, if it gave one, moved on by the sticks played since *)

(** Why a picture gives no place. *)
type unread =
  | Few_clear_maps  (** fewer than two maps read clearly, or agree faintly *)
  | Maps_disagree
      (** no two clear maps put the player in one place, or as many put them in
          another *)

(** What to make of a picture. *)
type verdict =
  | Believed of Goal_walk.pose  (** the player is here *)
  | Unexpected of Goal_walk.pose
      (** The maps agree on a place the walk did not expect. It may be true: ask
          again as [Lost (Some place)], the place moved on by the sticks. A
          player who is held stays behind it, and so [Unconfirmed]. *)
  | Unconfirmed of Goal_walk.pose
      (** The first reading while lost, or one the reading before does not bear
          out: a second must agree with it. *)
  | Unread of unread  (** the picture says nothing *)

val tilt : reading list -> float option
(** How far down the camera looks in the picture, degrees: the middle of the
    readings of {!clear_maps}, else of {!faint_maps}; [None] with fewer. *)

val judge : expected -> reading list -> verdict
(** The verdict on one picture's readings, one for each map that found a camera.
    The place is the middle of the largest group of clear maps that agree. *)
