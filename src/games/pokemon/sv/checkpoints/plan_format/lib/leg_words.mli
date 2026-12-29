(** The words for a leg's sides, slopes and grounds, and how a field that takes
    one of a few words is read. [where] prefixes an error, as in {!Json_field}.
*)

type 'a words = (string * 'a) list
(** Each word and what it means. *)

val sides : Sv_rules.Described_route.side words
(** ["left"] and ["right"]. *)

val slopes : Sv_rules.Described_route.slope words
(** ["down"] and ["up"]. *)

val grounds : Sv_rules.Described_route.ground words
(** ["grass"] and ["bare"]. *)

val one_of : where:string -> string -> 'a words -> string -> ('a, string) result
(** What the last string means; [Error] when it is none of the words. *)

val word :
  where:string -> string -> 'a words -> Json_field.obj -> ('a, string) result
(** What the field of this name says. *)

val word_opt :
  where:string ->
  string ->
  'a words ->
  Json_field.obj ->
  ('a option, string) result
(** As {!word}; [None] when the field is left out. *)
