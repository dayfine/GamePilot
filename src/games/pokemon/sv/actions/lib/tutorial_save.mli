(** The fork's tutorial save (PokemonSV_SaveGame.cpp): after 4 s, X every 4 s
    (at most 10) until the main menu, R, A at the Yes/No, B at the saved
    message, then its 1600 ms B mash ({!run}) or its save_game_from_overworld's
    way out, B for each read of the menu ({!run_to_overworld}).

    Where it differs: a talk left up when an X is due takes B, as
    save_game_from_overworld answers a dialog; and {!run_to_overworld} stops
    after 10 presses, or with no minimap once the menu is gone 2 s. *)

type screen = {
  menu_open : bool;
      (** The main menu shows, its cursor on a row or on the party side. *)
  overworld : bool;
      (** {!Sv_readers.Overworld.shown}; only {!run_to_overworld} reads it. *)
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
(** X every 4 s, at most 10, until the main menu shows; B instead of an X while
    a talk shows its advance arrow. *)

val run : game_steps -> (unit, Engine_run.Failure.cause) result
(** The tutorial's save, from the overworld or from the main menu already open,
    backed out of with the fork's blind 1600 ms B mash: for the tutorial's own
    programs, which save where no minimap shows. [save_failed] when the menu or
    the save's messages do not come. *)

val run_to_overworld : game_steps -> (unit, Engine_run.Failure.cause) result
(** The same save, for a checkpoint's end: B once for each read of the main menu
    and none once the overworld shows, where on foot it would toggle the crouch.
    [save_failed] also when the menu is still open after 10 presses. *)
