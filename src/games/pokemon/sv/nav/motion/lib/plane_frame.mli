(** Someone standing on a plane and looking a way: where the places around them
    are, ahead and to their right. A point is (along the plane's heading 0, to
    its right), in any one unit; on an area's plane, a {!Goal_walk.pose}'s [y]
    and [x]. Headings are degrees, right positive. GamePilot's own. *)

type point = Recorded_path.point
(** A place on the plane, or one ahead and to the right of someone. *)

type t = { at : point; heading : float }
(** Someone who stands there and looks that way. *)

val radians : float -> float
(** Degrees in radians. *)

val of_pose : Goal_walk.pose -> t
(** The player, looking as the camera does. *)

val seen_from : t -> point -> point
(** How far ahead and to the right a place of the plane is. *)

val placed : t -> point -> point
(** The place that far ahead and to the right: {!seen_from} back. *)

val carried : from:t -> onto:t -> point -> point
(** The place that is seen from [onto] as this one is from [from]. *)

val along_axes : float -> point -> point
(** A place or a speed of the plane along this heading, and to its right. *)
