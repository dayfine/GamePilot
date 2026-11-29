(** 8-bit grayscale images as a [core.gray_pixels@1] probe sends them: the
    pixels a template is cut from, and the zero-mean normalized
    cross-correlation the daemon's [core.template_ncc@1] scores a template with
    (OpenCV [TM_CCOEFF_NORMED]), so a program can check a template on the frames
    it was cut from before it uploads it. *)

type t = { width : int; height : int; pixels : string }
(** [width * height] bytes, row by row from the top-left. *)

val of_probe : Wire.probe_result -> t option
(** The image a [core.gray_pixels@1] result carries; [None] for another kind. *)

val get : t -> int -> int -> int
(** [get image x y], 0..255. [x], [y] must lie inside the image. *)

val crop : t -> x:int -> y:int -> w:int -> h:int -> t option
(** The [w] x [h] rectangle at [(x, y)]; [None] unless it lies wholly inside. *)

val ncc_at : t -> template:t -> x:int -> y:int -> float
(** The template's zero-mean normalized cross-correlation with the image at the
    placement whose top-left corner is [(x, y)] ([-1..1]; 0 when either has no
    variance), as OpenCV's [TM_CCOEFF_NORMED]. The placement must lie inside. *)

type placement = { score : float; x : int; y : int }
(** A template's best placement: its {!ncc_at} score and top-left corner. *)

val best_ncc :
  t -> template:t -> x:int -> y:int -> reach:int -> placement option
(** The best {!ncc_at} over the placements within [reach] pixels of [(x, y)] on
    each axis that lie inside the image; [None] when none does. *)
