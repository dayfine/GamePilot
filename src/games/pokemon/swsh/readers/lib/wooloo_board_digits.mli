(** The two numbers of the Wooloo count board's display ("17/20"), from its ink
    ({!Wooloo_board_ink}): two two-digit numbers either side of a slash, in a
    narrow seven-segment face slanted by the board's angle to the camera, and up
    close as separate lit dots. New code, no fork counterpart. *)

val numbers : Wooloo_board_ink.mask -> (int * int) option
(** The numbers left and right of the slash, as above; [None] when the ink does
    not read as two two-digit numbers on either side of a slash. *)
