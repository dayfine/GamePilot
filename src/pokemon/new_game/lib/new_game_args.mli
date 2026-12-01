(** A Pokémon new game's three choices as a plan event's args and a program's
    [--options]: the keys [language] (a tag), [look] (from 1) and [name], each
    optional, an option replacing the matching arg. Moved out of PLZA's
    autostory (its New_game_options and New_game_event's args) for the second
    game's new game; each game keeps its own languages, defaults and rules, and
    puts these over its choices. *)

type 'language t = {
  language : 'language option;
  look : int option;
  name : string option;
}
(** The choices given, each [None] when absent. *)

val none : 'language t
(** Nothing given. *)

val given : 'language t -> bool
(** Whether any choice is given. *)

type docs = { language_doc : string; look_doc : string; name_doc : string }
(** Each key's help line in [gamepilot run --options]. *)

val decls : tags:string list -> looks:int -> docs -> Run_options.declared list
(** The three keys, optional: [language] one of [tags], [look] 1 to [looks],
    [name] any text. *)

val of_run_options :
  of_tag:(string -> 'language option) ->
  Run_options.t ->
  ('language t, string) result
(** A run's checked options, read; [Error]
    ["--options language: not a language tag"] when [of_tag] knows no language
    by it. *)

val of_args :
  language:(string -> ('language, string) result) ->
  Json_field.obj ->
  ('language t, string) result
(** A [new_game] event's args, in order (a key given twice: the last); the first
    error, of [language] or
    ["<key>: the args are language (a tag), look (a whole number) and name (a
     string)"] for a key it does not know or a value of the wrong kind. *)

val refused_options : string
(** Why a series with no new game refuses these options: one that would do
    nothing is refused, not ignored. *)
