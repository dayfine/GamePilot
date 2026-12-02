(** New-game setup screens in Sword and Shield: the 2x5 language grid, the 2x4
    appearance lineup, and the final [Yes]/[No] confirmation screen.

    All three screens share a solid white background and mark the selected item
    with a bright mint-green highlight border. *)

val language_columns : int
(** Number of columns on the language picker grid (2). *)

val language_rows : int
(** Number of rows per column on the language picker grid (5). *)

val look_columns : int
(** Number of columns on the 2x4 appearance lineup grid (4). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Colour-stats probes for the white background and each mint-green selection
    border on [picture]. *)

val language_slot : Effects.measurements -> int option
(** [language_slot m] returns [Some idx] ([0..9], column-major: [0..4] on the
    left column from English to Italiano, [5..9] on the right column) when the
    language picker is shown and slot [idx] has the mint-green border. *)

val look_slot : Effects.measurements -> int option
(** [look_slot m] returns [Some look] ([1..8], row-major left-to-right,
    top-to-bottom) when the appearance lineup is shown and portrait [look] has
    the mint-green border. *)

val confirm_yes : Effects.measurements -> bool
(** [confirm_yes m] is [true] when the final confirmation screen is shown with
    the [Yes] button highlighted in mint green. *)
