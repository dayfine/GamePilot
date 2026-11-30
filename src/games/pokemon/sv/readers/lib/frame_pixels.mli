(** A box in the pixels of the 1920x1080 frame, where SV's new-game screens are
    measured (console A, 2026-11-30), and its probe on the game picture. *)

type t = { x : int; y : int; w : int; h : int }
(** Left, top, width and height in pixels of the 1920x1080 frame. *)

val box : t -> Wire.box
(** The box as fractions of the frame. *)

val probe_box : picture:Wire.box -> t -> Wire.box option
(** The box relative to the game picture at [picture], or [None] when it is not
    wholly inside ({!Switch.Picture_box.whole}). *)

val stats_probe : picture:Wire.box -> string -> t -> Wire.probe_spec option
(** A [core.color_stats@1] probe of that id over the box, every frame. *)
