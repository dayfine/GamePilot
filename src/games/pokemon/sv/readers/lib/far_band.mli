(** Reader: the camera's yaw against a view kept from before, by the far band
    (the picture's top 480 rows, above the horizon where the scene is far)
    shrunk to 160x40 gray ([core.gray_pixels@1] at a twelfth) and matched
    shifted (zero-mean normalised correlation over every shift of up to half the
    band's width and half its height). New for the Area Zero wild battles: a
    battle's camera opens within a few degrees of the overworld camera's yaw,
    and a fled battle's camera keeps the battle's; a walk turns the camera back
    onto the view it kept. No C++ counterpart: the fork's Area Zero walks follow
    a trained object detector's landmarks.

    The battle's camera sits lower than the walking one, so the match moves up
    and down as well; its UI (the foe's name plate) and the Pokémon in the band
    only lower the score. *)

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
