(** The TM case's list rows as text lines (pokefirered tm_case.c): a TM's move
    on {!Text_lines.tm_case_row}, an HM's on {!hm_row}, each read with its own
    names. CLOSE reads as no row. *)

val hm_row : int -> Text_lines.t
(** Row [i] (0..4) when it shows an HM: its name 13 pixels right of a TM's (an
    HM's number is one digit, printed from x 18). *)

val lines : Tm_moves.t -> int -> (Text_lines.t * string list) list
(** Row [i]'s two lines, the TM line with the TMs' moves and the HM line with
    the HMs', for {!Line_reading.probes}. *)

val pick : Tm_moves.t -> int -> Effects.measurements -> string option
(** The move row [i] shows (["WATERFALL"]), from {!lines}' probes; [None] for
    CLOSE, a blank row or another screen. *)
