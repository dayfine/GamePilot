(** Cyclomatic complexity per function: 1 + decision points ([if], [while],
    [for], [&&], [||], each [when] guard, and each match or handler arm after
    the first). A match whose arms have no guards and no decisions is a table
    lookup and adds nothing. *)

val check :
  Config.t -> changed:Changed_lines.t -> Parsed_source.t -> Finding.t list
(** Errors above [max_complexity], or above [complexity_advisory] when touched
    by a diff [changed]; advisory above [complexity_advisory] otherwise. *)
