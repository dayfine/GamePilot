(** The Switch's own keyboard in number mode, as a game opens it for a number
    (SwSh's uniform number at Motostoke Stadium): the bottom half of the system
    keyboard, digits 1 to 9 in a 3x3 grid over 0, with a backspace key and a
    tall OK key on the right. OK is grey while nothing is typed and solid teal
    once a digit is.

    Its background follows the console's system theme, black or white
    ({!Keyboard_theme}): the keys are dark grey on the dark theme, light grey on
    the light one, and either counts. Measured on console B's dark theme only
    (2026-12-06, images/keyboard/swsh-number-dark-*.png): the digit keys read
    (86, 86, 84) and their gaps (75, 75, 75); the OK key's strip below "OK" (99,
    101, 98) empty and (0, 255, 207) with a digit typed. The light theme's
    number pad is not captured: its keys are taken to be the light greys of
    console B's light name keyboards (236 and 245, gaps 221), and its lit OK key
    the same teal as the dark theme's, an assumption until a light capture shows
    it. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The pad's probes on [picture]: its digit keys' area (x 540 to 1360, y 580 to
    960 of a 1920x1080 frame) in both themes' greys, and the OK key's strip
    below its label (x 1420 to 1530, y 880 to 920). None when the box is not
    wholly in the picture. *)

val shown : Effects.measurements -> bool
(** The pad is open: most of its digit keys' area is either theme's grey
    ({!Keyboard_theme.keys_shown}). Grey menus and the code keyboard may pass
    too: look for the pad only where it opens. *)

val ok_lit : Effects.measurements -> bool
(** The pad is open ({!shown}) with its OK key lit teal (red at most 60, green
    at least 200, blue at least 160, channel stddevs summing to at most 30): a
    digit is typed. A save screen's teal over the OK key's place does not count,
    its keys' area being teal too. *)
