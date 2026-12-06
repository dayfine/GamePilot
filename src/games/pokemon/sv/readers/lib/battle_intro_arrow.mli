(** Reader: the white advance arrow of a battle intro's line, which has no
    dialog box (the trainer's "would like to battle!" over the close-up, 02.15's
    Blueberry welcome battle, console A, 2026-12-05). The arrow sits at about x
    1641 to 1659, y 900 to 912 (measured on a 640x360 run frame, scaled), right
    of the subtitle text; {!Dialog_box} reads only boxed lines.

    The same white count as {!Dialog_box}'s arrow, over a box a little larger
    than the arrow. On the battle's action and move menus that box reads no
    white (02.15 runs 2 and 3). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** One colour-count probe of white pixels around the arrow. *)

val shown : Effects.measurements -> bool
(** [true] when at least 4% of the box is white. *)
