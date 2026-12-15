(** Reader: SV battle move selection menu (slots 0..3). Uses the four stacked
    right-side move card backgrounds so it works across all game languages with
    four [Box_color] probes. The selected row reads about (252, 201, 0), the
    others about (52, 66, 84). A move with no PP left is greyed instead, even
    under the cursor, and its PP pill turns red: four more [Box_color] probes
    over the pills find it. With two or more such moves the cursor's lime arrow
    left of its row says which: three narrow [Box_color] probes per row. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Four [Box_color] probes over the right-hand solid background of move slots 0
    to 3, four over their PP pills (["sv.battle_move_menu.pp.<slot>"]) and three
    per row where the cursor's arrow stands
    (["sv.battle_move_menu.arrow.<slot>.<part>"]). *)

val read : Effects.measurements -> int option
(** The cursor's slot ([0..3]): the one yellow row, with slot 0 a row and
    another navy (or dark and even, over sand); else the one red pill's slot (a
    0-PP move under the cursor), or of several red pills the one slot with the
    cursor's arrow beside it. A row under a red pill may be merely dim and
    lightly textured. *)

val pills_with_digits : Effects.measurements -> int list
(** The slots whose PP pill shows digits (["10/10"]), in order. *)

val shown_with_pp : Effects.measurements -> int option
(** {!read}, only with PP digits on slot 2's or slot 3's pill. An action menu
    with its cursor on Battle can read as this menu on slot 1, and only those
    two pills lie over its plain rows. A move menu of one or two moves is not
    read; neither is one whose pills 2 and 3 went unmeasured. *)
