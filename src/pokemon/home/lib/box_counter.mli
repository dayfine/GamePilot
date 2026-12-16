(** Reader: Pokémon HOME's box number, the counter under HOME's box ("152/300").
    Reads by template matching (no OCR); all ten digit templates are required
    ({!complete}). Returns [None] rather than a wrong box number when any digit
    or length check is uncertain. *)

type templates = {
  slash : Effects.template_hash;  (** "/300" *)
  digits : (int * Effects.template_hash) list;  (** the digits with one *)
}
(** The counter's uploaded templates. *)

val complete : templates -> bool
(** All ten digits have a template. *)

val probes : templates -> Wire.probe_spec list
(** The slash's probe and one per digit template in every length's windows. *)

val shown : Effects.measurements -> bool
(** The counter's "/300" shows: the box screen. *)

val number : Effects.measurements -> int option
(** HOME's box number; [None] when the slash does not show or shows at no
    length's place, or that length's guard is not blank, or one of its digit
    windows reads no digit. *)

val counter_to_string : Effects.measurements -> string
(** The slash's score and place, and each length's windows' best digit and
    score, for a log line. *)
