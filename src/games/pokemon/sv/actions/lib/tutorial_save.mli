(** The fork's tutorial save (PokemonSV_SaveGame.cpp), which each SV AutoStory
    checkpoint of the tutorial makes first (PokemonSV_AutoStoryTools.cpp): after
    4 s, X every 4 s (at most 10) until the main menu, R, A at the Yes/No, B at
    the saved message, then B mashed 1600 ms. Moved from AutoStory's
    01.01-options checkpoint unchanged. *)

type screen = {
  menu_open : bool;
      (** The main menu shows, its cursor on a row or on the party side. *)
  yes_no : Sv_readers.Yes_no.t;  (** {!Sv_readers.Yes_no.read}. *)
  dialog : Sv_readers.Dialog_box.t;  (** {!Sv_readers.Dialog_box.read}. *)
}
(** What the save reads. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Story_input.submit;
  now : unit -> float;  (** The daemon's clock, ms. *)
  log : string -> unit;
}
(** What the save reads and does in the game. *)

val open_menu : game_steps -> (unit, Engine_run.Failure.cause) result
(** X every 4 s, at most 10, until the main menu shows. *)

val run : game_steps -> (unit, Engine_run.Failure.cause) result
(** Save from the overworld, or from the main menu already open, and back out;
    [save_failed] when the menu or the save's messages do not come. *)
