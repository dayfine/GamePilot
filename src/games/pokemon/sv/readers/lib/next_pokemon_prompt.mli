(** Reader: SV's two-row battle prompt right of the middle (1080p): a fainted
    lead's "next Pokémon / Run" in a wild battle, "Switch / Keep" before a
    trainer's next Pokémon. The fork reads its gradient arrow in box (0.50,
    0.51, 0.30, 0.10) (PokemonSV_WorldNavigation.cpp, PokemonSV_Battles.cpp,
    PokemonSV_SinglesBattler.cpp); GamePilot's own: this reads the rows' bars,
    as {!Yes_no} does, so it also tells the lit row. Any language. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** [core.color_stats@1] over a strip of each row's bar right of its text (x
    1585 to 1610; y 576 to 592 above row 0's text, y 708 to 722 below row 1's)
    and a strip right of the box (x 1660 to 1700, y 700 to 730). *)

val read : Effects.measurements -> int option
(** The lit row ([0] or [1]): one strip {!lit}, the other light grey, and the
    strip right of the box neither yellow nor light grey (a longer menu there).
    [None] otherwise; a flat white snowfield behind the box also reads [None].
*)

val lit : Switch.Solid_color.stats -> bool
(** The highlight's yellow, about (251, 208, 5): red 200 up, green 150 to 250,
    blue 40 at most, stddevs summing to 20 at most (a flame or a yellow wall
    reads blue 50 and up, or uneven). *)

val row_stats : Effects.measurements -> int -> Switch.Solid_color.stats option
(** Row [i]'s strip ([0] or [1]), for headroom reports. *)

val beside_stats : Effects.measurements -> Switch.Solid_color.stats option
(** The strip right of the box, for headroom reports. *)
