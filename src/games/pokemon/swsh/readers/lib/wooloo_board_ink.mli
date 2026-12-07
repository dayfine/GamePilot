(** The lit dots of the Wooloo count board's display, from a
    [core.gray_pixels@1] box around a dark blob that may be the board's panel
    ({!Wooloo_board}): the bright pixels the dark panel encloses. The board's
    light wooden frame lies outside the panel, so it is never ink. New code, no
    fork counterpart. *)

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
