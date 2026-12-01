(** The fork's save_game_tutorial ([PokemonSV_SaveGame.cpp]), the save each SV
    AutoStory checkpoint of the tutorial makes first
    ([checkpoint_reattempt_loop_tutorial]): after 4 s, X every 4 s (at most 10)
    until the main menu, R, A at the Yes/No, B at the saved message, then B
    mashed 1600 ms. Moved from 001's {!Change_settings} unchanged. *)

type screen = {
  main_menu : int option;  (** {!Sv_readers.Main_menu.cursor}. *)
  yes : bool option;  (** {!Sv_readers.Yes_no.yes_highlighted}. *)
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
(** Save from the overworld and back out; [save_failed] when the menu or the
    save's messages do not come. *)
