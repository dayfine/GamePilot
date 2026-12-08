(** Reader: PLZA's SAVE dialog (R on the main menu), its "Last Saved" line, and
    the current time shown in the top panel. GamePilot's own.

    "Last Saved" is read whole so languages with different date/time layouts
    read the same way (any language whose line fits the box works; French is
    checked on synthetic copies). The two times use different font sizes and are
    only compared against readings of the same field via {!same_time}. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The panel's, the button's and the two times' probes. *)

val shown : Effects.measurements -> bool
(** The SAVE dialog is open: the panel strip over 0.90 white and the button over
    0.70 dark. *)

val last_saved : Effects.measurements -> float list option
(** The "Last Saved" columns' dark shares, left first; [None] without the
    dialog. *)

val current_time : Effects.measurements -> float list option
(** The current time's columns' and rows' dark shares, as {!last_saved}; [None]
    without the dialog. *)

val same_time : float list -> float list -> bool
(** Two {!last_saved} readings, or two {!current_time} readings, show the same
    time. *)
