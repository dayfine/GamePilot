(** Reader: camera yaw against a kept upper-frame band (top 480 rows shrunk to
    160x40 gray via [core.gray_pixels@1]). Built for Area Zero wild-battle
    recovery (a fled battle keeps the battle camera's yaw, so a walk turns back
    to the kept view) and visual stall checks. No C++ counterpart. *)

val id : string
(** Probe id (["sv.far_band"]). *)

val box : Switch.Native_box.t
(** The 1920x1080 frame's top 480 rows. *)

val width : int
(** 160: the band's width in its own pixels. *)

val height : int
(** 40. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** [core.gray_pixels@1] over {!box} at a twelfth, every frame (6.4 KB). *)

val read : Effects.measurements -> Gray_pgm.t option
(** The band; [None] when the probe is missing or not {!width} x {!height}. *)

type reading = {
  yaw_deg : float;
      (** How far the camera is turned from the kept view, degrees, > 0 right
          ({!Yaw_compass}'s sign). *)
  rise_px : int;
      (** How far the scene moved down in the band, its own pixels: the camera's
          pitch and height. *)
  score : float;  (** The match's correlation, -1 to 1. *)
  margin : float;
      (** How far it outscores the best match more than 9 band pixels across
          from it. *)
}
(** The current view against the kept one. *)

val min_score : float
(** 0.5: below it the views do not show the same scene (a rock face up close, a
    Pokémon filling the band). *)

val min_margin : float
(** 0.06: below it the scene repeats (the meadow's cliffs). *)

val locate : reference:Gray_pgm.t -> current:Gray_pgm.t -> reading option
(** The best shift of [current] on [reference], regardless of {!min_score};
    [None] when either is not {!width} x {!height} or is flat. *)

val measure : reference:Gray_pgm.t -> current:Gray_pgm.t -> reading option
(** {!locate} when it scores {!min_score} or more, by {!min_margin} or more. *)
