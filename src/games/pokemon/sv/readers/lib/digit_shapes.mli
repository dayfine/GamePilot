(** Reader: a number in light digits on a dark background, read from a
    [core.gray_pixels@1] box by the digits' shapes, with no template and no
    text: the same shapes read the thin digits of Scarlet in Traditional Chinese
    and the bold ones of Violet in English (console A, 2026-12-05, the Pokédex's
    caught and battled counts). Language-independent: the digits are the only
    text read, and every language writes them with these ten shapes.

    How a box reads. The ink is every pixel at least halfway from the box's
    20th-percentile grey to its brightest (a box whose brightest is within 60 of
    that grey holds no number). The ink's 8-connected blobs at least 0.6 of the
    tallest's height are the digits, left to right; each must be 16 to 34 game
    pixels tall (the counts are 26) and clear of the box's left and right edges,
    and there are 1 to 4 of them.

    How a digit reads, from its blob's mask (its bounding box, the blob's own
    pixels only): two holes (background not reached from outside, 4-connected,
    at least 1% of the box and 3 pixels) make an 8. A row between 0.55 and 0.85
    of the height inked across 90% of the width, with the top 12% of rows and
    the bottom 12% each inked across at most half and 35% of the columns, makes
    a 4 (a 4 whose triangle closes has a hole, one whose does not has none). One
    hole: a 0 when the ink above it and below it differ by at most 0.1 of the
    height, a 6 when the ink above is 0.15 more, a 9 when the ink below is. No
    hole: a 1 when the mask is at most 0.48 as wide as tall (or one column, in
    the middle third, is inked down 97% of the rows, at most 0.62 as wide); a 7
    when the top rows are inked across 85% of the width, the bottom across at
    most 55% and the ink between 0.62 and 0.8 of the height centres left of
    0.55; a 2 when the bottom rows are inked across 85% and the lower band's ink
    centres left of 0.54; a 5 when the ink between 0.2 and 0.35 of the height
    centres left of 0.42; a 3 when it centres right of 0.45 and the lower band
    right of 0.5. Anything else reads no digit, and the number does not read.

    The shapes were checked on every real count (Scarlet 238, 242, 125, 126;
    Violet 238, 241, 125, 127: no 0 or 9 in either font, 6 only in the thin one
    and 7 only in the bold), which the tests keep, and, while the shapes were
    written, on 0 to 9 drawn in system sans fonts at 28 and 40 px (DIN Alternate
    Bold, Arial, Helvetica, Avenir Next, Verdana, Tahoma, Hiragino Sans,
    Trebuchet MS, Helvetica Neue), each read right; those are not kept, so 0 and
    9 have no test from a capture. *)

type gray = { width : int; height : int; pixels : string }
(** A box's grey pixels, row by row ([width * height] bytes), as
    [core.gray_pixels@1] gives them. *)

val probe :
  picture:Wire.box -> id:string -> Switch.Native_box.t -> Wire.probe_spec list
(** A [core.gray_pixels@1] probe over the box, every frame; none when the box is
    not wholly in the picture. *)

val gray : Effects.measurements -> string -> gray option
(** The probe's pixels, when there are any. *)

val number : gray -> int option
(** The number the box shows, as above; [None] when any part of it does not
    read. *)

val read : Effects.measurements -> string -> int option
(** {!number} of the probe's pixels. *)
