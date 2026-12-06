(** Comments that say when, where or by whom a fact was found instead of what
    the code does (review rule R32, [.agents/rules/review-rules.md]). In a
    [comment_provenance] tree, a comment of a non-test [.ml] or [.mli] may not
    hold a calendar date (a year from 2000 on, month and day, in digits with
    dashes; one right after a double quote is an example value and passes) or
    one of the config's [provenance_phrase]s (the name of the console a run was
    on). A doc comment longer than [doc_comment_lines_advisory] is reported as
    advisory. *)

val check : Config.t -> path:string -> string -> Finding.t list
(** [check config ~path text] over a source file's text: at most one
    [comment_provenance] finding per comment, and one advisory
    [doc_comment_length] per long doc comment, each at the comment's first line.
    Files outside the [comment_provenance] trees pass, and so does a file the
    compiler's lexer refuses (the [parse] check reports it). *)
