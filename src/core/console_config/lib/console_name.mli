(** The console a person names on the command line, by its id or name in the
    forms people type: ["console-b"], ["Console-B"], ["b"], ["B"] or
    ["console b"]. *)

(** What a name finds. *)
type 'a found =
  | Found of 'a  (** exactly one console *)
  | Unknown  (** none, in any form *)
  | Ambiguous of 'a list  (** the most exact form that matches names these *)

val find :
  id:('a -> string) -> name:('a -> string) -> 'a list -> string -> 'a found
(** Tries, most exact first: the id; the id in any case; the id without
    ["console-"]; the name in any case. The first form that matches decides. *)

val ids : id:('a -> string) -> 'a list -> string
(** The consoles' ids, comma-separated, for messages. *)

val lookup :
  id:('a -> string) ->
  name:('a -> string) ->
  'a list ->
  string ->
  ('a, string) result
(** {!find}, an [Error] naming the configured ids when none matches (or saying
    to run [gamepilot setup] when none is configured) and the matches when a
    form names several. *)
