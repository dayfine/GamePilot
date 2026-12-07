(** The Wooloo of Turffield's Gym mission on screen: white sheep in a grass pen
    that the player rolls north onto a blue mat, seen from the camera behind the
    player. One [core.find@1] probe finds the brightest near-grey, and the
    reader names each blob by its shape at its depth: wool, the player's shirt,
    the mat's pictures, or something small. Touching Wooloo make one blob. The
    count board's Wooloo picture can pass for wool. New code, no fork
    counterpart. *)

(** What a blob is. *)
type kind =
  | Wool  (** one Wooloo or several touching *)
  | Player  (** part of the player: level with them and smaller than a sheep *)
  | Thin  (** little of its box is white: a picture or line on the mat *)
  | Small  (** too small for a sheep at its depth: the bucket, a flower *)

type blob = {
  kind : kind;
  x : float;  (** centre of the blob's box, pixels of a 1920x1080 frame *)
  y : float;
  area : float;  (** its pixels *)
  radius : float;  (** half the longer side of its box *)
  cut : bool;
      (** its box touches the left, right or bottom edge of the frame: the blob
          may go on off screen, so its centre and area are short *)
  cut_below : bool;
      (** cut at the bottom edge only: the blob goes on south of the frame *)
}
(** One white blob of the probe. *)

type shape = {
  min_fill : float;  (** least share of its box the blob covers *)
  large_area : float;
      (** pixels from which a blob is a flock, merged with gaps between its
          sheep (the mat's pictures and lines are smaller) *)
  large_min_fill : float;  (** least share of its box such a blob covers *)
  width_share : float;
      (** least width (height, for a blob cut at the side) over a Wooloo's
          expected width at its depth *)
  player_row_width_share : float;  (** the same, in the player's rows *)
  height_share : float;  (** least height over the expected width *)
}
(** What the reader asks of a blob to call it wool, and of one to call it the
    player. *)

val shape : shape
(** The reader's thresholds, measured on frames of the pen. *)

val expected_width : float -> float
(** A lone Wooloo's width in pixels when its box's centre is at this row (the
    camera's perspective, measured on frames of the pen). *)

val in_player_rows : float -> bool
(** Whether a box centred on this row is level with the player, whose white
    shirt the camera keeps there. *)

val probe_id : string
(** The [core.find@1] probe's id. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The [core.find@1] probe over the frame below the top strip. *)

val min_fill : Wire.Blob_find.blob -> float
(** The share of its box a blob must cover to be wool, by its area. *)

val kind_of : Wire.Blob_find.blob -> kind
(** What a blob of the probe is, by its fill and its size at its depth
    ({!shape}). *)

val read : Effects.measurements -> blob list
(** Every blob, named, top to bottom; none when the probe is missing. *)

val wool : Effects.measurements -> blob list
(** The blobs of wool, top to bottom. *)

val player : Effects.measurements -> (float * float) option
(** The centre of the player's blob nearest the middle column (the camera keeps
    the player there unless a wall stops it), or [None] when no blob is the
    player's. *)
