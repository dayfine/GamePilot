(** The two numbers of the Wooloo count board's display ("17/20"), from its ink
    ({!Wooloo_board_ink}). New code, no fork counterpart.

    The board writes both numbers in two digits ("00/20") in a narrow
    seven-segment face, slanted by the board's angle to the camera, and up close
    as separate lit dots. The ink is closed with a square of radius 0, 1, ... 4
    in turn (dots a few pixels apart join at the larger ones) until it reads.

    How the ink reads. Its 8-connected blobs at least 0.6 of the tallest's
    height are the glyphs: exactly five, each at least 0.8 of the tallest and 12
    pixels tall and clear of the box's edges. Each glyph's slant is the shear
    (-0.6 to 0.6 of its height, in steps of 0.025) that makes it narrowest; the
    middle glyph is the slash when its slant exceeds the median of the other
    four's, the digits' slant, by at least 0.12.

    How a digit reads, sheared upright by the digits' slant: a 1 when it is at
    most 0.2 as wide as tall and at most 0.6 as wide as the widest of the four
    (the face's 1 is a stem with a short flag; seen at a slant from the side,
    every digit is narrow, and only the 1 is much narrower than the others).
    Otherwise by its segments: the share of each segment's area that is ink, on
    at 0.4 and more, off at 0.22 and less, with any segment between those
    reading no digit. The segments lie in bands of the height (top 0 to 0.15,
    upper 0.2 to 0.4, middle 0.42 to 0.58, lower 0.6 to 0.8, bottom 0.85 to 1)
    and of the width (left 0 to 0.3, centre 0.25 to 0.75, right 0.7 to 1). The
    face's 7 has a short stroke down from its top left, which lights the upper
    left segment. A 0, 1, 2, 6 and 7 were seen on the board; 3, 4, 5, 8 and 9
    read by the usual seven segments (a 9 with or without its bottom), unseen.
*)

val numbers : Wooloo_board_ink.mask -> (int * int) option
(** The numbers left and right of the slash, as above; [None] when the ink does
    not read as two two-digit numbers on either side of a slash. *)
