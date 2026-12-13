(** Reader: a number in light digits on a dark background, read from a
    [core.gray_pixels@1] box by the digits' shapes, with no template and no
    text: the same shapes read Scarlet's thin digits in Traditional Chinese and
    Violet's bold ones in English (the Pokédex's caught and battled counts).
    Language-independent: the digits are the only text read, and every language
    writes them with these ten shapes.

    How a box reads. The ink is every pixel at least halfway from the box's
    20th-percentile grey to its brightest (a box whose brightest is within 60 of
    that grey holds no number). The ink's 8-connected blobs at least 0.6 of the
    tallest's height are the digits, left to right; each must be 16 to 34 game
    pixels tall and clear of the box's left and right edges, and there are 1 to
    4 of them.

    A digit is told from its blob's mask: two holes make an 8; else a full-width
    crossbar low in it makes a 4; else one hole makes a 0, 6 or 9 by where the
    ink lies above and below the hole, and no hole the rest, by how widely its
    top and bottom rows are inked and where its ink centres. Anything else reads
    no digit, and the number does not read. The thresholds are in the code; 0
    and 9 have no test from a capture. *)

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

type glyph = { right : int; top : int; bottom : int; digit : int option }
(** A blob of ink: its right column, top and bottom rows, and the digit it reads
    as, if any. *)

val blobs_right_to_left : gray -> glyph list
(** Every blob at least a digit's least height tall (16 px), rightmost first;
    one cut by the box's edge or taller than a digit reads no digit. Empty when
    the box holds no ink. For a number ending a line of text ({!Box_screen}). *)
