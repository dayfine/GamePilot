(** Reader for the Boxes' box title ("Box 1", "ボックス1") as its glyphs' inked
    1080p columns, and whether it names Box 1. Box 1 ends in a narrow "1" (3 to
    10 px wide, at most 0.68 of the glyph before it: ~0.67 after Latin "x" and
    ~0.24–0.58 after CJK; digits 2..9 are 12+ px at 1080p and "11" is 1.0). *)

type t = { glyphs : (int * int) list }
(** Each glyph's first and last inked column, left to right, in 1080p pixels. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The band's [core.line_shares@1] probe. *)

val read : Effects.measurements -> t option
(** The glyphs; [None] with no inked column or no probe. Read it on the Boxes
    only ({!Boxes_screen}): a white fade inks the whole band. *)

val same : t -> t -> bool
(** The first glyph's left end, the last glyph's ends, within 3 px: the same
    title, read twice. *)

val box_one : t -> bool
(** The title names Box 1, as above. *)

val text : t -> string
(** Its glyphs' widths, for a log line ("20 25 25 9"). *)
