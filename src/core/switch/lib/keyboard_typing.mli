(** Typing text on the Switch's own keyboard as a game opens it for a name,
    reading the cursor ({!Code_keyboard.cursor}) before each key, so it starts
    wherever the cursor is and corrects a dropped move: a port of the fork's
    NintendoSwitch_SystemKeyboardTyping.cpp (branch [lab/dev-plza-slice1]), with
    NintendoSwitch_KeyboardEntryMappings.cpp's QWERTY layout and
    NintendoSwitch_KeyboardCodeEntry.cpp's key-to-key path. Other layouts
    (AZERTY, QWERTZ) are not supported: the presses would type other characters.
*)

type game_steps = {
  read_cursor : unit -> Code_keyboard.key option;
      (** The key under the cursor, once the inputs are done. *)
  read_text_pixels : unit -> int;
      (** The text field's white pixels ({!text_pixels}), once the inputs are
          done. *)
  submit : Wire.command list -> unit;
      (** Send inputs and return once they are done. *)
  log : string -> unit;
      (** A line for the run's log: each move toward a key (the cursor read, the
          key, the moves, the try) and each read with no cursor. *)
}
(** What the typer reads and does on the keyboard. *)

val key_of_char : char -> Code_keyboard.key option
(** The first page's key for a character (a letter in either case); [None] for
    one not on it. *)

val missing : string -> string
(** The characters of the text no key types, in order; [""] when every one has a
    key. *)

type move = { button : Wire.button; wraps : bool }
(** One D-pad move; [wraps] when it wraps round a side (a longer release). *)

val path : from:Code_keyboard.key -> Code_keyboard.key -> move list
(** The moves from one key to another: up or down to the row, then along it the
    shorter way round the twelve columns (the right column the twelfth). *)

val type_text : game_steps -> string -> (unit, string) result
(** Types the text, each character's key reached by the cursor and checked to
    add to the text field. [Error] before any press when a character has no key,
    else when the cursor does not reach a key or a key adds nothing to the field
    (a wrong case is not caught). *)

val probes : Wire.probe_spec list
(** {!Code_keyboard.probes} and the text field's, on the whole 1920x1080 frame
    (the daemon's [native] viewport). *)

val text_pixels : Effects.measurements -> int
(** The text field's white pixels (every channel over 190; x 0.03 to 0.90, y
    0.17 to 0.275 of the frame, above its underline), counted as on the 1080p
    frame; 0 with no probe. A typed "1" adds about 110. *)
