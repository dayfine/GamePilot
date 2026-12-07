(** The comments of a source file, as the compiler's lexer reads them. *)

type t = {
  line : int;  (** The line the comment starts on, 1-based. *)
  offset : int;  (** Its first character's offset in the file. *)
  text : string;
      (** Its text between the delimiters; a doc's starts with [*]. *)
}
(** One comment. *)

val read : string -> t list
(** [read text]: every comment in order; none when the lexer refuses the text.
*)
