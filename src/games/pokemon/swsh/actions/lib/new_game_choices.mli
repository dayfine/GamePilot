(** New-game choices in Sword and Shield: the language, the look and the trainer
    name, and whether the new-game action can play them.

    Sword and Shield's language picker is a 2x5 grid (ten entries, including
    hiragana and kanji Japanese); the name is typed on the Switch keyboard's
    Latin page ({!Switch.Keyboard_typing}). *)

val tags : string list
(** The ten language tags in column-major grid order:
    [["en"; "es"; "fr"; "de"; "it"; "ja-hira"; "ja"; "ko"; "zh-hans";
     "zh-hant"]]. *)

val language_index : string -> int option
(** [language_index tag] is the 0-based column-major slot ([0..9]) of [tag] on
    SwSh's language picker, or [None] when [tag] is not in {!tags}. *)

type t = {
  language : string;  (** A tag of {!tags}. *)
  look : int;  (** 1 to 8: left to right along the top row, then the bottom. *)
  name : string;  (** The player's trainer name. *)
}
(** The new game's three choices. *)

val default : t
(** English, look 1, ["Shield"]. *)

val name_limit : int
(** 12, the Switch English keyboard's character limit. *)

val problem : t -> string option
(** Why the new-game action cannot play the choices, before any press: an
    unknown language tag, a look outside 1 to 8, an empty name, one over
    {!name_limit} characters, or one with a character the keyboard's first page
    has no key for. *)

val decls : Run_options.declared list
(** The options [language], [look] and [name]
    ({!Pokemon_new_game.New_game_args.decls}), for the registry entry. *)

val over_options : Run_options.t -> t -> (t, string) result
(** The choices with each CLI option given in place of its own
    ({!Pokemon_new_game.New_game_args.of_run_options}). *)

val of_args : Json_field.obj -> (t, string) result
(** A [new_game] event's args ({!Pokemon_new_game.New_game_args.of_args}:
    [language], [look], [name], each {!default}'s value when absent); [Error]
    naming an unknown arg or a wrong type. *)

val describe : t -> string
(** For the log: [en, look 1, "Shield"]. *)
