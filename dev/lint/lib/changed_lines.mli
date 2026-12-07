(** Which lines a change touches, so a check can hold only new or changed text
    to its rule. Read from {i dev/lint/changed_lines.sh}'s output. *)

type t
(** Every line, or the lines a change adds or changes. *)

val all : t
(** Every line of every file: the whole-tree mode. *)

val is_all : t -> bool
(** Whether [t] is {!all} (whole-tree mode rather than a diff). *)

val parse : string -> (t, string) result
(** [parse text] reads [PATH LINE] lines; a malformed one is an error. *)

val touches : t -> path:string -> first:int -> last:int -> bool
(** Whether lines [first] to [last] of [path] hold a touched line. *)
