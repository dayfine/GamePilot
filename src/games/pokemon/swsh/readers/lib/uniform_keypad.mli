(** The number keypad Motostoke Stadium's sign-up desk opens for the uniform
    number: digits 1 to 9 and 0 in a grid, with a backspace key and a tall OK
    key on the right. OK is grey while nothing is typed and solid teal once a
    digit is (console B, 2026-12-06). The keys are neutral grey, which tells the
    keypad from the save screen's teal in the same place. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Probes for the keypad's OK key and its keys on [picture]. *)

val ok_lit : Effects.measurements -> bool
(** [true] when the OK key is lit teal: the keypad is open with a digit typed.
*)
