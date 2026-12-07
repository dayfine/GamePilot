(** The Switch's own keyboard in number mode: the bottom half of the system
    keyboard, digits 1 to 9 in a 3x3 grid over 0, with a backspace key and a
    tall OK key on the right. OK is grey while nothing is typed and solid teal
    once a digit is. Its keys follow the console's system theme
    ({!Keyboard_theme}), and either counts. *)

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
