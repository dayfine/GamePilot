(** The living dex's Boxes 5-7 (docs/design/frlg/FRLG-Shiny-Living-Dex.md,
    section 8): the 65 species past #151 a FireRed or LeafGreen save can hold,
    packed in national order, each at a fixed slot. A species the save can't
    have yet keeps its slot empty, so later arrivals never shift the rest; the
    last 25 slots of Box 7 are Unown B to Z ({!Unown_slots}). Pure. *)

val boxes : int list
(** Boxes 5..7. *)

val species : string list
(** The 65 species slugs, in national order (Sentret first, Deoxys last). *)

val slot : string -> (int * int) option
(** [(box, pos)] of a species past #151 (pos 0..29), or [None] for a species no
    FRLG save can hold past #151. *)
