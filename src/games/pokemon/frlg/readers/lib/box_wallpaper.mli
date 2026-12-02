(** Reader: whether the PC box screen's title bar shows the Stars wallpaper
    ([WALLPAPER_STARS] in pret pokefirered [include/pokemon_storage_system.h],
    loaded as [sWallpaperTiles_Stars] in
    [src/pokemon_storage_system_graphics.c]). New, not in the fork.

    Samples three strips on the right half of the title bar ([x 162-193], clear
    of the hand pointing at the title and of box names):
    - top border ([y 17-18], {!border_probe}): Stars has a magenta border; every
      other wallpaper is tan, blue, grey or orange;
    - sky ([y 20-22]) and ground ([y 34-35]): shared with
      {!Pc_box_screen.title_sky_probe} and {!Pc_box_screen.title_ground_probe}.

    A frame reads as Stars when the farthest Euclidean RGB distance across the
    three strips from Stars' reference colours is at most {!max_stars_distance}.
    Measured on mGBA (all 16 wallpapers) and Switch console B (all 13 settled
    kept title frames from [2026-11-30-01-box-census-testing-6]), each shifted
    by [dev/reader_fixtures/shift_frame.py]. *)

val border_probe : Wire.probe_spec
(** The title bar's top-border strip probe ([x 162-193, y 17-18]). Callers that
    already subscribe to {!Pc_box_screen.probes} only need to add this probe. *)

val probes : Wire.probe_spec list
(** Standalone probe set: {!border_probe}, {!Pc_box_screen.title_sky_probe}, and
    {!Pc_box_screen.title_ground_probe}. *)

val max_stars_distance : float
(** 75.0: the farthest Euclidean RGB distance across the three strips that still
    reads as Stars. *)

val stars_distance : Effects.measurements -> float option
(** The farthest Euclidean RGB distance across border, sky and ground from
    Stars' reference colours; [None] when any probe is missing. *)

val stars : Effects.measurements -> bool option
(** [Some true] when {!stars_distance} is at most {!max_stars_distance},
    [Some false] when above, [None] when any probe is missing. *)
