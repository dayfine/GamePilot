(** Reader: SV battle move selection menu (slots 0..3). Uses the four stacked
    right-side move card backgrounds so it works across all game languages with
    four [Box_color] probes. The selected row reads about (252, 201, 0), the
    others about (52, 66, 84). A move with no PP left is greyed instead, even
    under the cursor, and its PP pill turns red: four more [Box_color] probes
    over the pills find it. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Four [Box_color] probes over the right-hand solid background of move slots 0
    to 3, and four over their PP pills (["sv.battle_move_menu.pp.<slot>"]). *)

val read : Effects.measurements -> int option
(** The cursor's slot ([0..3]): the one yellow row, with slot 0 a row (only dim,
    under a red pill) and another row navy (or dark and even, over orange sand);
    with no yellow row, the one red pill, its row dim and every other row
    unselected (a 0-PP move under the cursor). *)
