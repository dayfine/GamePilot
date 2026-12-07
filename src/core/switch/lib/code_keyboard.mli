(** The Switch's own keyboard as a game opens it for a code (PLZA's Mystery Gift
    code): typing a code with the D-pad and A, moving key to key round the
    disabled keys (I, O, Z and the punctuation). The cursor read is the fork's
    NintendoSwitch_SystemKeyboardDetector.cpp (branch [ns/system-keyboard]).
    Only the QWERTY layout, the one English and French games open, is supported:
    on AZERTY or QWERTZ the presses would type other characters. Both the dark
    theme's grey keys and the light theme's count as the keyboard. *)

type key = { row : int; col : int }
(** A key: row 0 the digits, column 0 the leftmost. *)

val first_key : key
(** "1", where the keyboard opens. *)

val key_of_char : char -> key option
(** The enabled key for a character (letters in either case); [None] for a
    disabled or absent one. *)

val normalize : string -> string
(** The code as typed: upper case, spaces and hyphens dropped. *)

val presses : from:key -> string -> (Wire.button list, string) result
(** The D-pad moves and A presses that type the code (after {!normalize}) from
    the cursor at [from]: per character, along its row then its column when
    neither path crosses a disabled key, else along its column then its row.
    [Error] naming the first character no enabled key types. *)

val probes : Wire.probe_spec list
(** The keyboard's probes on the whole 1920x1080 frame (the daemon's [native]
    viewport). *)

val shown : Effects.measurements -> bool
(** The keyboard is open: most of its keys' area (x 0.10 to 0.80, y 0.50 to 0.85
    of the frame) is either theme's grey keys ({!Keyboard_theme.keys_shown}),
    and a cursor reads ({!cursor}). The dark HOME menu passes too (its grey, its
    tile cursor's cyan): look for the keyboard only where it opens. *)

val cursor : Effects.measurements -> key option
(** The key under the cursor in the first four rows, from its border's cyan (red
    under 130, green over 160, blue over 170, green over red by 60); [None] when
    too little cyan shows (under 0.0005 of the frame). *)

val type_code :
  log:(string -> unit) -> picture:Wire.box -> string -> (unit, string) result
(** On the open keyboard: reads the cursor, then presses the code's keys.
    [Error] before any press when the picture is not the whole frame, the
    keyboard is not open, or the code has a character no enabled key types. *)
