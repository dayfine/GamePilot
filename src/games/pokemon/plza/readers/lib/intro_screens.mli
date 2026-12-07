(** Reader: the new game's screens before "Confirm Choices": the language list,
    the look picker and the name keyboard (any layout), by their layout. Ported
    from PokemonLZA_AutoStoryIntroScreens.cpp and the highlighted-row test of
    PokemonLZA_AutoStoryHighlightedRow.cpp (branch [lab/dev-plza-slice1]), their
    boxes and thresholds.

    Not ported: the HOME tile's title, the keyboard's "0/N" counter and Confirm
    Choices' name and language, which the fork reads by OCR. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The probes the readers need, for a game picture at [picture] in the frame.
*)

val language_entries : int
(** 10. *)

val language_entry : Effects.measurements -> int option
(** On the language list, the highlighted entry (0 to 9); [None] on any other
    screen, or with a probe missing. *)

val look_picker_shown : Effects.measurements -> bool
(** The look picker shows, highlighted or not. *)

val looks : int
(** 8. *)

val highlighted_look : Effects.measurements -> int option
(** On the look picker, the highlighted look (1 to 8: left to right along the
    top row, then the bottom one); [None] while none is, while the card moves,
    and on any other screen. *)

val name_keyboard_shown : Effects.measurements -> bool
(** The Switch's name keyboard (Latin, Hangul or Chinese, light or dark theme).
*)
