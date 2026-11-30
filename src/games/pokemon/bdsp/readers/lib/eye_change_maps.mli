(** What changes in each captured frame of the pixels around the eye, for
    {!Eye_blink_frames} and {!Eye_template_cut}: each frame is compared, pixel
    by pixel, with the median of the frames 0.2 to 0.4 s before it and with the
    median of those 0.2 to 0.4 s after it, each shifted to line up with the
    frame (the player sways a few pixels in a few tenths of a second, his whole
    picture with him) and allowing a pixel more, and keeps the smaller
    difference. A blink (shut for about 0.1 s) differs from both; a slow sway
    differs from neither by much. Frames come in as a capture runs, and each map
    is worked out once, when the frames after it are in. Not a port (issue
    #423). *)

type frame = { t_ms : float; image : Gray_image.t }
(** One captured frame: when the daemon took it and the pixels around the eye.
    Every frame of a capture has the same size, and they come in time order. *)

type t
(** The frames of one capture and the maps worked out so far. *)

val create : unit -> t
(** A capture with no frame yet. *)

val add : t -> frame -> unit
(** Adds the next frame. *)

val of_frames : frame array -> t
(** A capture of these frames. *)

val length : t -> int
(** The frames so far. *)

val frame : t -> int -> frame
(** Frame [i], from 0; it must exist. *)

val alignment : reach:int -> Gray_image.t -> reference:Gray_image.t -> int * int
(** How far the reference's picture sits from the image's, two images of one
    size: the [(dx, dy)] within [reach] on each axis for which the image's pixel
    [(x, y)] differs least from the reference's [(x + dx, y + dy)], compared
    over the image's inside. *)

val change_map : t -> int -> float array option
(** Frame [i]'s change, one value (0..255) per pixel row by row; [None] when no
    frame lies 0.2 to 0.4 s before it or none after it (the capture's first and,
    for now, last 0.2 s). *)

val settle : t -> unit
(** Works out the maps whose frames are all in that were not yet: called as
    frames come, it spreads the work over the capture instead of leaving it to
    the first look at the maps. *)
