(** Reader: PLZA's SAVE dialog (R on the main menu), and its "Last Saved" time.
    Ours:

    - the dialog: a strip of its white panel (260, 280, 1400, 14), every channel
      200 or over, 1.00 there and 0.67 at most on a gift's card, with its dark
      "Save Progress" button (640, 722, 640, 56), every channel 110 or under,
      0.94 there. The button alone is no proof (a black fade or the dimmed gift
      list fill it); where the panel strip is white elsewhere (a white fade, a
      text box, the settings) the button's share is 0.05 at most;
    - "Last Saved": its line (258, 856, 1000, 32), the label, the date and the
      time, short of the Cancel button (1545), dark text on white, as the share
      of each column's (and row's) pixels with every channel under 120. Two
      readings are the same time when their shares differ by 0.3 at most in all.
      The line is read whole, as each language lays it out its own way: a box
      over English's minutes alone would hold French's date.

    - the current time: its date and time under their label in the top panel
      (690, 356, 380, 60), read the same way. It is set in a larger type than
      "Last Saved", and the two are never compared: the current time is read for
      its change only.

    Read before saving and again after, the save counts as done when "Last
    Saved" changed: the digits that differ least (6 and 8, on a synthetic 18:18
    copy of the one capture) read 0.53 apart at least, in every colour shift,
    and a static dialog read twice 0.00. Any language whose line fits the box
    reads the same way; one whose date or time sits past x 1258, or on another
    row, does not. The French layout is checked only on synthetic copies. *)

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
