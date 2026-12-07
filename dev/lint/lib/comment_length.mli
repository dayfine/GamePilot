(** Comments kept short (review rule R35, [.agents/rules/review-rules.md]). In a
    [comment_length] tree, a non-test file's comment may hold at most
    [max_item_doc_lines] lines when it documents a type, value, constructor or
    field of an [.mli], [max_module_doc_lines] for any other [.mli] comment and
    [max_comment_lines] in an [.ml], counting lines with text. *)

val check :
  Config.t -> changed:Changed_lines.t -> path:string -> string -> Finding.t list
(** [check config ~changed ~path text]: a [comment_length] finding at the first
    line of each comment over its limit that holds a [changed] line. *)
