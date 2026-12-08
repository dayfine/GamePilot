(** Every check over the configured tree. *)

val run :
  ?changed:Changed_lines.t -> Config.t -> (Finding.t list, string) result
(** Findings after the exceptions file is applied, sorted by path and line; long
    comments, extended comment hygiene, touched complex functions and waived
    [interface_docs] fail where they hold a [changed] line. [Error] for a
    missing root or an unreadable exceptions file. *)
