(** Reader: the Pokédex opened from the Start menu, its table of contents and
    its numerical list (pret pokefirered src/pokedex_screen.c): which screen
    shows, the list's arrow and a row's caught mark. New: the fork reads
    neither. The names and numbers are text, read elsewhere. Headroom on shifted
    mGBA frames: the bars' hue 0.022 against 0.04, the panel's channel 220
    against 190, the arrows and mark twice their floors. *)

val probes : Wire.probe_spec list
(** Every probe the readers below need. *)

val contents_shown : Effects.measurements -> bool
(** The table of contents with its arrow on NUMERICAL MODE: KANTO or NATIONAL
    (where it stays after the national list closes). *)

val list_shown : Effects.measurements -> bool
(** The numerical list. *)

val cursor_row : Effects.measurements -> int option
(** The list's arrow: the shown row (0..8) it is on; [None] off the list. *)

val caught : Effects.measurements -> int -> bool
(** The list shows, and its shown row [row] has the caught mark. *)

(** {1 Thresholds} *)

val tan : Wire.rgb
(** The bars' hue, as channel shares: (198, 181, 140) on mGBA. *)

val lime : Wire.rgb
(** The bars' hue on the Switch's green Pokédex: (178, 208, 0). *)

val max_tan_distance : float
(** A bar: its hue within this of {!tan}'s ({!Solid_color.is_solid}), or... *)

val max_lime_distance : float
(** ...within this of {!lime}'s (0.046 on a frame shifted grey 10 levels)... *)

val max_bar_stddev_sum : float
(** ...and flat: the channels' stddev summed at most this. *)

val min_panel_channel : float
(** The list's right panel (x 206 to 235, y 40 to 129), off white: each
    channel's mean at least this... *)

val max_panel_stddev_sum : float
(** ...and flat: the table of contents' counts and circle are not. *)

val min_arrow_share : float
(** The contents' arrow, dark (each channel at most {!Cursor_column.dark_max}):
    at least this share of its box. *)

val red_low : int
(** The caught mark's red: red at least this... *)

val red_high : int
(** ...green and blue at most this ((236, 48, 0), (220, 48, 16) and (196, 48,
    40) on mGBA; its pale highlight and white not counted). *)

val min_caught_share : float
(** The mark: that red at least this share of its box. *)
