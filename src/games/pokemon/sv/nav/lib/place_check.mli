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

val clear : clear
(** 25 points: chance fits stay below. A rival over 0.6 of the matches means the
    picture fits two places. 0.25 and 1.5 degrees: a wider spread leaves the
    place open. *)

val maps_agree : near
(** 0.5: right maps differ by their own error, wrong ones by more. *)

val as_expected : near
(** 0.7 and 6 degrees: a walk's sticks drift less between two readings, and a
    reading further off is more likely wrong than the sticks. *)

(** What is known of the place before the picture. *)
type expected =
  | Walking of Goal_walk.pose
      (** where the sticks have the player when the picture was taken *)
  | Lost of Goal_walk.pose option
      (** nothing, as after a flee; with the reading before this one, moved on
          by the sticks since, if there was one *)

(** Why a picture gives no place. *)
type unread =
  | Few_clear_maps  (** fewer than two maps read clearly *)
  | Maps_disagree  (** no two clear maps put the player in one place *)

(** What to make of a picture. *)
type verdict =
  | Believed of Goal_walk.pose  (** the player is here *)
  | Unexpected of Goal_walk.pose
      (** The maps agree on a place the walk did not expect. It may be true (a
          player held by a rock): ask again as [Lost (Some place)]. *)
  | Unconfirmed of Goal_walk.pose
      (** The first reading while lost, or one the reading before does not bear
          out: a second must agree with it. *)
  | Unread of unread  (** the picture says nothing *)

val judge : expected -> reading list -> verdict
(** The verdict on one picture's readings, one for each map that found a camera.
    The place is the middle of the largest group of clear maps that agree. *)
