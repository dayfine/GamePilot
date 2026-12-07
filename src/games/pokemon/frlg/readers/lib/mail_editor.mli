(** Reader: the Yes/No box the Easy Chat mail editor shows after START, and
    which answer its arrow is on. Ported from the fork's
    Programs/Farming/PokemonFRLG_ItemDuplication.cpp. It sits right of
    {!Dialog.yes_no_cursor}'s box, so that reader misses it. Where it differs:
    {!Cursor_column} counts the arrow's dark pixels on YES and on NO, where the
    fork matches a template on YES only, so NO reads as NO, not as no box. *)

val probes : Wire.probe_spec list

val yes_box : Wire.box
(** The fork's [mail_confirmation_arrow_box]. *)

val confirm_arrow : Effects.measurements -> bool option
(** [Some true] with the arrow on YES, [Some false] on NO, [None] with no clear
    arrow (no box). *)
