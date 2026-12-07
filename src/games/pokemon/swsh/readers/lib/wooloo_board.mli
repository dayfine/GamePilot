(** The count board beside the mat of each pen of Turffield's Gym mission: a
    dark display in a light wooden arrow, reading the Wooloo on this pen's mat
    over the 20 the pen needs ("17/20"). Each pen starts at 00/20 and its bales
    fall at 20/20; the count goes down when the Yamper drive Wooloo off the mat.
    Its place and size on screen change with the player's distance, so it is
    read in two steps, over two frames. New code, no fork counterpart.

    First a [core.find@1] probe over the whole picture finds dark red blobs (red
    at most 80, green and blue at most 40, 300 pixels or more): the display's
    unlit panel is one, or two when its digits cut it apart from far. The four
    largest that are at least 0.8 as wide as tall (the panel beside the player,
    seen from its end, is about as tall as wide), at most 700 pixels each way
    (the panel beside the player is under 600; shadows across the screen are
    larger) and fill at least 0.2 of their box are the candidates. Then a
    [core.gray_pixels@1] probe over each candidate's blob, grown by 15% of its
    size and 4 pixels on each side, gives the grey pixels its ink
    ({!Wooloo_board_ink}) and numbers ({!Wooloo_board_digits}) are read from.
    The count reads when at least one candidate reads, the ones that read agree,
    the second number is 20 and the first at most 20. *)

type count = { herded : int; total : int }
(** The board's numbers: the Wooloo on the pen's mat (left of the slash) and the
    pen's total, 20 (right of it). *)

val pen_total : int
(** 20: every pen's total, the only one the board reads. *)

val probe_id : string
(** The [core.find@1] probe's id. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The [core.find@1] probe for the panel's dark blobs. *)

type candidate = {
  box : Switch.Native_box.t;  (** where its grey pixels are read *)
  blob : Wooloo_board_ink.area;  (** the dark blob, in the box's pixels *)
}
(** A dark blob that may be the board's panel. *)

val candidates : Effects.measurements -> candidate list
(** The candidates of the frame's dark blobs, largest first; none when the probe
    found no blob that may be the panel. *)

val gray_id : int -> string
(** The [core.gray_pixels@1] probe's id for the [i]th candidate. *)

val gray_probes : picture:Wire.box -> candidate list -> Wire.probe_spec list
(** A [core.gray_pixels@1] probe over each candidate's box, every frame. *)

val count_of : Wooloo_board_ink.gray -> candidate -> count option
(** The count one candidate's grey pixels show; [None] when they do not read. *)

val read : Effects.measurements -> candidate list -> count option
(** The count the candidates' grey probes show, as above; [None] when no
    candidate reads, two read differently, or the board is not in view. *)
