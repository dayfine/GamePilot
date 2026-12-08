(** Shared types, validation and option wiring for a Pokémon new game's three
    choices: language, look and trainer name. *)

type 'language t = {
  language : 'language;  (** The chosen language (a tag or game enum). *)
  look : int;  (** 1-based slot on the look picker. *)
  name : string;  (** The player's trainer name. *)
}
(** A new game's three choices. *)

val utf8_length : string -> int
(** Count of UTF-8 characters (non-continuation bytes) in a string. *)

val look_problem : looks:int -> int -> string option
(** [Some] message when [look] is outside [1..looks], else [None]. *)

val name_problem : limit:int -> string -> string option
(** [Some] message when [name] is empty, has a character off the Switch
    keyboard's first page, or exceeds [limit] UTF-8 characters; else [None]. *)

val over : 'language New_game_args.t -> 'language t -> 'language t
(** Replace each field present in the args, keeping the rest. *)

val over_options :
  of_tag:(string -> 'language option) ->
  Run_options.t ->
  'language t ->
  ('language t, string) result
(** Read checked CLI options via {!New_game_args.of_run_options} and overlay
    them onto the choices. *)

val of_args :
  language:(string -> ('language, string) result) ->
  default:'language t ->
  Json_field.obj ->
  ('language t, string) result
(** Parse a [new_game] event's JSON args via {!New_game_args.of_args} and
    overlay them onto [default]. *)

val describe : tag:('language -> string) -> 'language t -> string
(** Format choices for logs, e.g. [en, look 1, "Kosmos"]. *)
