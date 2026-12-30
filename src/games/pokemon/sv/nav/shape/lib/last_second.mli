(** What the last second of pictures showed, joined. GamePilot's own. *)

type t
(** Its pictures, two by two. *)

val nothing : t
(** Before the first. *)

val add : camera_at:(float -> Ground_points.camera) -> t -> Seen_points.t -> t
(** With this, the next in time. It starts afresh when more than half a second
    lies between the last one's newer picture and this one's older, or when the
    two overlap in time. *)

val points : t -> Ground_points.point list
(** From where the player stands in the newest picture. *)
