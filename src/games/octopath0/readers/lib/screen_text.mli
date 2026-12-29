(** One line of the game's text, read by the daemon ([core.ocr@1]) and matched
    against the words that can stand there ({!Game_words}). A line takes the
    daemon about 45 ms, so a set of probes read on every frame holds few. *)

val probe :
  picture:Wire.box -> id:string -> Switch.Native_box.t -> Wire.probe_spec list
(** Reads the line of text in the box; none when the box is not wholly in the
    game's picture. The box holds that one line and little else. *)

val line : Effects.measurements -> string -> string option
(** The text probe [id] read, as the model spells it; [None] when it read none.
*)

val find : 'a Game_words.t -> Effects.measurements -> string -> 'a option
(** What the word probe [id] read means; [None] when it is none of the words. *)
