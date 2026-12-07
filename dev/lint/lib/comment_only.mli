(** Checks whether two OCaml sources differ only in comments and whitespace. *)

val equal_code : string -> string -> bool
(** [equal_code before after] is [true] when [before] and [after] lex to the
    same OCaml token stream after skipping comments and docstrings, and [false]
    on any token difference or lex error. *)
