(** Connected blobs in a binary image of [w * h] pixels, for readers of digits
    in grey pixels (SV's Digit_shapes, SwSh's Wooloo board): the pixels [want]
    holds, grouped by the steps between neighbours. *)

val neighbours8 : (int * int) list
(** The eight steps to a pixel's neighbours, diagonals included. *)

val neighbours4 : (int * int) list
(** The four steps to a pixel's neighbours across its edges. *)

val components :
  w:int ->
  h:int ->
  want:(int -> int -> bool) ->
  steps:(int * int) list ->
  (int * int) list list
(** Each blob's pixels as [(x, y)], blobs in the order their first pixel comes
    row by row. *)

type extent = { x0 : int; y0 : int; x1 : int; y1 : int }
(** A blob's bounding box, its last column and row included. *)

val extent : (int * int) list -> extent
(** The pixels' bounding box. *)
