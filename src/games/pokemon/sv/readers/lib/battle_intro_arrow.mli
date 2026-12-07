(** Reader: the white advance arrow of a battle intro's line, which has no
    dialog box (a trainer's "would like to battle!" over the close-up), right of
    the subtitle text; {!Dialog_box} reads only boxed lines.

    The same white count as {!Dialog_box}'s arrow, over a box a little larger
    than the arrow. The battle's action and move menus show no white there. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** One colour-count probe of white pixels around the arrow. *)

val shown : Effects.measurements -> bool
(** [true] when at least 4% of the box is white. *)
