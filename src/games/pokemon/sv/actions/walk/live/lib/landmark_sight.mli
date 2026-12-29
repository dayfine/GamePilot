(** Where a landmark lies, as one picture shows it. GamePilot's own. *)

type t = {
  left : float;  (** its left edge, degrees on the ground, right of its ahead *)
  right : float;  (** its right edge, the same way *)
  at_ms : float;  (** of the picture *)
}
(** What it spans, seen from the camera. *)

val of_box : camera:float -> at_ms:float -> Switch.Native_box.t -> t
(** What this box of the picture spans, with the camera in this direction. *)

val middle : t -> float
(** The direction halfway between its edges. *)
