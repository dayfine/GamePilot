(** Every check over the configured tree. *)

val run :
  ?changed:Changed_lines.t -> Config.t -> (Finding.t list, string) result
(** Findings after the exceptions file is applied, sorted by path and line; long
    comments only where they hold a [changed] line (default: all). [Error] for a
    missing root or an unreadable exceptions file. *)
