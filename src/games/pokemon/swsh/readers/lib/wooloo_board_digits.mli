(** The two numbers of the Wooloo count board's display ("17/20"), from its ink
    ({!Wooloo_board_ink}). New code, no fork counterpart.

    The board writes both numbers in two digits ("00/20") in a narrow
    seven-segment face, slanted by the board's angle to the camera, and up close
    as separate lit dots. The ink is closed with a square of radius 0, 1, ... 4
    in turn (dots a few pixels apart join at the larger ones) until it reads.

    How the ink reads. Its five tallest blobs, clear of the box's edges, are the
    glyphs; each is sheared to its narrowest, and the middle one is the slash
    when it leans clearly more than the other four. Each digit, sheared upright
    by their slant, is a 1 when it is much narrower than the others (the face's
    1 is a stem with a short flag), and otherwise reads by which of its seven
    segments are lit; a segment neither clearly lit nor clearly dark reads no
    digit. The face's 7 has a short stroke down from its top left, which lights
    the upper left segment, and its 9 may lack its bottom. *)

val numbers : Wooloo_board_ink.mask -> (int * int) option
(** The numbers left and right of the slash, as above; [None] when the ink does
    not read as two two-digit numbers on either side of a slash. *)
