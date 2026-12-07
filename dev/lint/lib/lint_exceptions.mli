(** The exceptions file: one waived finding source per line,
    [CHECK PATH REASON...]. [PATH] is a file, or a directory covering every file
    below it. A line without a reason is an error, and an entry that waives
    nothing is a finding, so the file only lists live debt. *)

type entry = { check : string; path : string; reason : string; line : int }
(** One line of the file: what it waives ([check], [path]), why, and its line
    number. *)

val parse : string -> (entry list, string) result
(** [parse text] reads the file's contents; blank lines and [#] comments are
    skipped, a malformed line is an error naming its line. *)

val apply :
  ?changed:Changed_lines.t ->
  ?max_waivers:(string * int) list ->
  file:string ->
  entry list ->
  Finding.t list ->
  Finding.t list
(** [apply ?changed ?max_waivers ~file entries findings] drops waived findings,
    except [interface_docs] on lines touched in [changed], and reports stale
    entries and any check exceeding [max_waivers]. *)
