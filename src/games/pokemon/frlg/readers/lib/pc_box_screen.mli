(** Reader: the box screen of MOVE POKéMON, for the one slot a check looks at.
    The PKMN DATA panel's occupied test is ported from the fork's
    Inference/Box/PokemonFRLG_BoxCellOccupiedDetector.cpp/.h. GamePilot's own:
    the hand's shadow over an empty first slot, the wallpaper, the panel's
    gender mark and held-item line, the title menu's arrow and the quick hand.
*)

val probes : Wire.probe_spec list
(** The panel's lower part, the held-item line, the first slot's shadow box, the
    wallpaper strip, the gender mark's box and the title menu's arrow: every
    probe the functions below read. *)

val title_menu_row : Effects.measurements -> int option
(** The arrow's row (0 JUMP, 1 WALLPAPER, 2 NAME, 3 CANCEL) on the menu A opens
    on the box title in MOVE POKéMON ({!Cursor_column}); [None] with no menu. *)

val hand_quick : Effects.measurements -> bool option
(** The hand over the box's first slot is the quick hand SELECT turns on
    (pokefirered [ToggleCursorMultiMoveMode]: a yellow glove, the normal one
    white): at least {!min_quick_share} of its box in {!quick_yellow}. For the
    ACE trigger; read only with the hand on the first slot. *)

val quick_yellow : Color_count.range
(** Red 225..255, green 200..255, blue 40..150: the quick glove's yellow
    (brightened x1.1 its green is 254; the normal glove's white has blue 255).
    Desert's title bar (231, 198, 99) lies outside (green) and right of the box.
*)

val min_quick_share : float
(** 0.12: the quick hand fills 0.20-0.25 of the box on mGBA, the normal hand 0.
*)

val panel_occupied : Effects.measurements -> bool option
(** The fork's test: the panel's stddev sum over {!min_panel_stddev}. *)

val min_panel_stddev : float
(** 10, the fork's. Measured on mGBA: an empty slot's panel 0, the ACE Pokémon's
    200 and more. *)

val holds_item : Effects.measurements -> bool option
(** PKMN DATA's held-item line has text: the channel stddevs' sum over
    {!min_panel_stddev} in x 2-69, y 134-143, where pokefirered
    [PrintDisplayMonInfo] prints the item's name in the small font (window 0 at
    (0, 88), the text at (6, 44)); flat with no item or an empty slot. *)

val hand_on_first_slot : Effects.measurements -> bool option
(** The hand's shadow fills at least {!min_shadow_share} of the first slot's
    shadow box. Only over an empty slot. *)

val shadow : Color_count.range
(** Red 50..115, green 75..140, blue 90..160: the shadow (82, 107, 123) with 25
    or more each way; the wallpapers (Forest, Desert) and the box frame lie
    outside. *)

val min_shadow_share : float
(** 0.25: the shadow fills 28 of the box's 13 x 7 pixels (0.31) on mGBA. *)

val desert_wallpaper : Effects.measurements -> bool option
(** The strip's mean is tan: red over green by at least 15, green over blue by
    at least 20 (mGBA: 41 and 50). Forest (green over red, (156, 204, 101) on
    mGBA) is not. *)

val male : Effects.measurements -> bool option
(** The male symbol's core blue (r 0..100, g 0..210, b 190..255; excludes the
    panel's lilac (148, 148, 173) and the female mark's red) fills at least 0.15
    of its box (mGBA: 0.231 on male, 0 on female and empty panels). *)

(** {1 The title's wallpaper} *)

(** The four wallpapers a new game gives the boxes. *)
type wallpaper =
  | Forest  (** Green sky, grey-green ground. *)
  | City  (** Blue sky, pale grey ground. *)
  | Desert  (** Grey sky, dark grey ground. *)
  | Savanna  (** Pale blue sky, yellow-green ground. *)

val default_wallpaper : int -> wallpaper
(** Box [n]'s (from 1) wallpaper in a new game: Forest, City, Desert, Savanna in
    turn (pokefirered [ResetPokemonStorageSystem]). The player can change it; a
    save keeps it. *)

val wallpaper_name : wallpaper -> string
(** ["Forest"], as the game's WALLPAPER menu names it. *)

val title_wallpaper : Effects.measurements -> wallpaper option
(** Which of the four the box title's bar shows, by its sky and ground each
    within {!max_wallpaper_distance} (Euclidean, RGB) of the wallpaper's; [None]
    for any other wallpaper or a frame without the box screen. GamePilot's own.
*)

val title_sky_id : string
(** Probe id for the title bar's sky strip ([x 162-193, y 20-22]). *)

val title_ground_id : string
(** Probe id for the title bar's ground strip ([x 162-193, y 34-35]). *)

val title_sky_probe : Wire.probe_spec
(** The title bar's sky strip probe, shared with {!Box_wallpaper}. *)

val title_ground_probe : Wire.probe_spec
(** The title bar's ground strip probe, shared with {!Box_wallpaper}. *)

val max_wallpaper_distance : float
(** 50: a default's own frames, shifted, lie at most 40 from its colours; the
    nearest other wallpaper (Pokémon Center's, against Forest) 60. *)
