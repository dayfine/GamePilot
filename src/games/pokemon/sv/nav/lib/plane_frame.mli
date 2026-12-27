(** Someone standing on an area's plane and looking a way: where the places
    around them are, ahead and to their right. A point is (along the plane's
    heading 0, to its right), in seconds of running: a {!Goal_walk.pose}'s [y]
    and [x]. Headings are degrees, right positive. GamePilot's own. *)

type point = Recorded_path.point
(** A place on the plane, or one ahead and to the right of someone. *)

type t = { at : point; heading : float }
(** Someone who stands there and looks that way. *)

val of_pose : Goal_walk.pose -> t
(** The player, looking as the camera does. *)

val seen_from : t -> point -> point
(** How far ahead and to the right a place of the plane is. *)

val placed : t -> point -> point
(** The place that far ahead and to the right: {!seen_from} back. *)
