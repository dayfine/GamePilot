(** Reader: SV's main menu (X), ported from the fork's [MainMenuDetector]
    (PokemonSV/Inference/PokemonSV_MainMenuDetector.cpp): where the cursor is,
    on the tutorial's two-row list at the right (Options, Save) or on a party
    card at the left. The fork finds the gradient arrow beside the cursor; this
    reader reads the yellow highlight instead (1080p). The fork's row 6, the
    ride below the party, is not read: no frame of it lit. The full list after
    the tutorial is read by {!Menu_rows}. *)

val rows : int
(** How many rows the tutorial's menu has, and so how many strips are read: 2.
*)

val options_row : int
(** The row {!cursor} returns with Options highlighted: 0. *)

val save_row : int
(** The row {!cursor} returns with Save highlighted: 1. *)

val strip_box : int -> Switch.Native_box.t
(** Row [i]'s strip, counted from the top: x 1700 to 1780, y 265 to 295 moved 80
    down per row. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The rows' strips. *)

val cursor : Effects.measurements -> int option
(** The highlighted row, one strip yellow and the other slate
    ({!Menu_colors.slate}); [None] on any other screen. *)

val party_slots : int
(** The party column's cards read: 6. *)

val party_probes : picture:Wire.box -> Wire.probe_spec list
(** The party cards' four boxes each: the name strip, the corner, the name's
    first letters and the HP bar's left end. *)

val party_card : Effects.measurements -> int -> bool option
(** Whether party card [k] reads as {!party_cursor} reads the card under the
    cursor (both strips yellow, the name's letters, an HP bar's colour), or
    [None] when any of its four boxes is missing from the measurements: a wire
    log recorded before they were probed. *)

val lead_card_lit :
  Effects.measurements ->
  fallback:(Switch.Solid_color.stats -> bool) ->
  Switch.Solid_color.stats ->
  bool
(** Whether the main menu's cursor is on the lead's card, given its name strip's
    colours: {!party_card} of the lead where its four boxes were probed, else
    [fallback] of the strip, the reader's rule from before the card was read, so
    a wire log recorded then replays the same. *)

val lone_highlight : Effects.measurements -> others:string list -> bool
(** Whether a lit row of the list at the right is the menu's one highlight: none
    of the [others] rows' strips (probe ids) yellow ({!Menu_colors.yellow}) and
    one read through the panel ({!Menu_colors.through_panel}). *)

val party_fainted : Effects.measurements -> int -> bool option
(** Whether party card [k]'s HP bar shows a fainted Pokémon's empty track at its
    left end (dark olive, about (80, 86, 50) on a lit card), not a fill; [None]
    when the bar's box is not probed ({!party_probes}). *)

val party_cursor : Effects.measurements -> int option
(** The party card under the cursor, 0 (the lead) to 5: the one card with both
    strips yellow ({!Menu_colors.yellow}), dark letters at the name's start and
    an HP bar's colour at the bar's left end. [None] when no card or more than
    one reads so: the cursor is on the list, or the menu is shut. *)
