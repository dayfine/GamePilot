(** Reader: how far the map app's (Y) map moved under its cursor between two
    frames, at the default zoom, by matching the map's window of one frame
    against the other's (zero-mean normalised correlation, coarse to fine), the
    screen-fixed cursor left out.

    Not in the fork: Programs/PokemonSV_WorldNavigation.cpp moves the cursor for
    a time scaled from the distance and never measures the move. *)

val id : string
(** Probe id (["sv.map_shift_pixels"]). *)

val box : Switch.Native_box.t
(** x 540 to 1665, y 276 to 870 of the 1920x1080 frame: the map's window right
    of its side buttons and under its zoom bar. *)

val frame_px_per_map_px : int
(** 3: at the default zoom a map px (the fly places' 640-wide frame) is 3 px of
    the 1080p frame. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** [core.gray_pixels@1] over {!box}, the latest frame's. *)

val window_of : Gray_pgm.t -> Gray_pgm.t option
(** {!box}'s native pixels shrunk to map px (each the mean of a 3x3 block):
    375x198; [None] when the pixels are not {!box}'s size. *)

val read : Effects.measurements -> Gray_pgm.t option
(** {!window_of} the probe's pixels; [None] when the probe is missing. *)

type shift = {
  east : float;  (** The cursor's move east on the map, map px. *)
  north : float;  (** Its move north, map px. *)
  score : float;  (** The match's correlation, -1 to 1. *)
  margin : float;
      (** How far it outscores the best match more than 6 px from it (1 with
          none): the sea's stripes match many moves almost alike. *)
}
(** The cursor's move between two windows: the map's own move, reversed. *)

val min_score : float
(** 0.5, the least score {!measure} takes. *)

val min_margin : float
(** 0.05, the least margin {!measure} takes. *)

val locate :
  expected:float * float ->
  before:Gray_pgm.t ->
  after:Gray_pgm.t ->
  shift option
(** The best match of [after] on [before] for a cursor move within a square
    about [expected] (east, north): 30 px plus half the larger axis each way.
    Regardless of {!min_score}; [None] when no move leaves a quarter of the
    window overlapping or either window is flat. *)

val measure :
  expected:float * float ->
  before:Gray_pgm.t ->
  after:Gray_pgm.t ->
  shift option
(** {!locate} when it scores {!min_score} or more, by {!min_margin} or more. *)
