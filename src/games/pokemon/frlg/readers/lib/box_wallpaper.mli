(** Reader: whether the PC box screen's title bar shows the Stars wallpaper
    ([WALLPAPER_STARS] in pret pokefirered [include/pokemon_storage_system.h]).
    New, not in the fork. It reads three strips on the title bar's right half,
    clear of the hand and the box name: the top border (magenta only on Stars),
    the sky and the ground. *)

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
