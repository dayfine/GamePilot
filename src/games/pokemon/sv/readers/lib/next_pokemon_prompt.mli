(** Reader: SV's two-row prompt right of the middle of a battle (1080p), as the
    fork's [GradientArrowWatcher next_pokemon] reads it in the box (0.50, 0.51,
    0.30, 0.10) (Programs/PokemonSV_WorldNavigation.cpp, Battles/
    PokemonSV_SinglesBattler.cpp, PokemonSV_Battles.cpp). A wild battle shows it
    when the lead faints ("Send in the next Pokémon" over "Run"; 選擇下一隻 寶可夢 / 逃走
    in Traditional Chinese); a trainer battle, before the trainer sends a
    Pokémon in ("Switch Pokémon" over "Keep current Pokémon"). Its box is
    right-aligned at x 1632, row 0 at y 570 to 648 and row 1 at y 650 to 736.

    GamePilot's own: the fork finds the gradient arrow left of the highlighted
    row; this reads the rows' bars right of their text instead, as {!Yes_no}
    does, so it also tells which row is highlighted. Colours only, so any
    language. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** [core.color_stats@1] over a strip of each row's bar right of its text (x
    1585 to 1610; y 576 to 592 above row 0's text, y 708 to 722 below row 1's)
    and a strip right of the box (x 1660 to 1700, y 700 to 730). *)

val read : Effects.measurements -> int option
(** The highlighted row ([0] or [1]) when one row's strip is {!lit} and the
    other's light grey ({!Menu_colors.light_grey}), and the strip right of the
    box is neither yellow ({!Menu_colors.yellow}) nor light grey: a longer menu
    (the Pokémon Center's list, a Yes/No, a meal's servings) goes on there.
    [None] otherwise, or when a strip is unread. A snowfield as flat and white
    as the box behind it reads [None]. *)

val lit : Switch.Solid_color.stats -> bool
(** The highlight's yellow, about (251, 208, 5): red 200 up, green 150 to 250,
    blue 40 at most, stddevs summing to 20 at most (a flame or a yellow wall
    reads blue 50 and up, or uneven). *)

val row_stats : Effects.measurements -> int -> Switch.Solid_color.stats option
(** Row [i]'s strip ([0] or [1]), for headroom reports. *)

val beside_stats : Effects.measurements -> Switch.Solid_color.stats option
(** The strip right of the box, for headroom reports. *)
