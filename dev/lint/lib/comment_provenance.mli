(** Comments that leak run history, changelog wording or retired lab scripts
    instead of stating what the code does (R32, R34, R9 in
    [.agents/rules/review-rules.md]). Dates and configured [provenance_phrase]s
    fail anywhere in a [comment_provenance] tree; extended provenance, changelog
    and lab-script checks apply where a comment holds a changed line. *)

val check :
  ?changed:Changed_lines.t ->
  Config.t ->
  path:string ->
  string ->
  Finding.t list
(** [check ?changed config ~path text] returns at most one [comment_provenance]
    finding per comment, at its first line. Files outside [comment_provenance]
    trees or refused by the lexer pass; [changed] defaults to
    {!Changed_lines.all}. *)
