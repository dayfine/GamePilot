(** The lit dots of the Wooloo count board's display, from a
    [core.gray_pixels@1] box around a dark blob that may be the board's panel
    ({!Wooloo_board}). New code, no fork counterpart.

    The panel is the dark component (grey at most 30 above the box's 5th
    percentile, 4-connected) with the most pixels in the blob's box. Inside it
    are the pixels that panel pixels enclose on all four sides (in their row and
    in their column) and are not panel. The ink is those inside pixels at least
    halfway from the panel's median grey to the inside's 99th percentile; a
    panel whose inside is within 50 grey of its own median shows nothing. The
    board's light wooden frame lies outside the panel, so its pixels, as bright
    as the digits, are never ink. *)

type gray = { width : int; height : int; pixels : string }
(** A box's grey pixels, row by row ([width * height] bytes), as
    [core.gray_pixels@1] gives them. *)

type area = { left : int; top : int; right : int; bottom : int }
(** A rectangle of the box's pixels, its last column and row included. *)

type mask = { w : int; h : int; on : bool array }
(** A binary image: [on.(y * w + x)]. *)

val ink : gray -> blob:area -> mask option
(** The ink inside the panel that the blob's area mostly covers, as above;
    [None] when the box holds no dark pixels in that area or the panel shows
    nothing. *)

val closed : mask -> int -> mask
(** The mask closed with a square of side [2r + 1] (grown, then shrunk): the lit
    dots of a near board, apart by a few pixels, join into strokes. *)
