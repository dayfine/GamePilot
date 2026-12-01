(** 00.00-new-game's choices: the language, the look and the name, and whether
    00.00-new-game can play them. As PLZA's ({!Plza_story.New_game_choices}),
    with SV's languages: the nine of its language list, by tag. The name is
    typed on the Switch keyboard's Latin page ({!Switch.Keyboard_typing}), which
    the keyboard opens on in every language tried: English (console A,
    2026-11-30, Violet) and Traditional Chinese (Scarlet, the same day);
    00.00-new-game plays Spanish, French, German, Italian, Japanese and
    Simplified Chinese as well, untried; the checkpoints after it read the
    game's text in English and Traditional Chinese only, so a run past the new
    game is refused in the others before it starts. Korean is refused before any
    press, untried. *)

val tags : string list
(** ["en"; "es-ES"; "fr"; "de"; "it"; "ja"; "ko"; "zh-Hans"; "zh-Hant"]. *)

val typed : string -> bool
(** Whether 00.00-new-game types a name in the language of this tag. *)

type t = {
  language : string;  (** A tag of {!tags}. *)
  look : int;  (** 1 to 8: left to right along the top row, then the bottom. *)
  name : string;  (** The player's name. *)
}
(** The new game's three choices. *)

val default : t
(** English, look 1, "Kosmos" (PLZA's). *)

val name_limit : int
(** 12, the English keyboard's "0/12". *)

val problem : t -> string option
(** Why 00.00-new-game cannot play the choices, before any press: a tag not on
    the list, a language it does not type in, a look outside 1 to 8, an empty
    name, one over {!name_limit} characters or one with a character the
    keyboard's first page has no key for. *)

val decls : Run_options.declared list
(** The options [language], [look] and [name]
    ({!Pokemon_new_game.New_game_args.decls}), for the registry entry. *)

val over_options : Run_options.t -> t -> (t, string) result
(** The choices with each option given in place of its own
    ({!Pokemon_new_game.New_game_args.of_run_options}, any tag read: {!problem}
    checks it). *)

val of_args : Json_field.obj -> (t, string) result
(** The [new_game] event's args ({!Pokemon_new_game.New_game_args.of_args}:
    [language], [look], [name], each the default when absent); [Error] naming an
    unknown arg or a wrong type. *)

val describe : t -> string
(** For the log: [en, look 1, "Kosmos"]. *)
