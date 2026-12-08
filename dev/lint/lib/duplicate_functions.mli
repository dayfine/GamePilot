(** Mechanical clone check across library functions. Normalises each non-trivial
    function body's parse tree (alpha-renaming local bound variables and
    dropping locations and attributes) and flags identical copies. *)

val check : changed:Changed_lines.t -> Parsed_source.t list -> Finding.t list
(** Groups non-trivial functions with identical normalised bodies across the
    parsed files. Emits errors in diff mode for groups touching [changed], and
    advisories in whole-tree mode. *)
