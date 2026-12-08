(** Start a new Scarlet/Violet save from the Switch HOME menu up to the opening
    movie: launch the game, choose language, character look and name, and
    confirm Ready!.

    Not in the fork: PokemonSV_AutoStory_Segment_00.cpp starts after character
    creation. Reuses shared Switch/new-game steps where screens match. *)

type screen = {
  home : bool;  (** The HOME menu, lit. *)
  language_row : int option;
      (** {!Sv_readers.Language_list.highlighted_row}. *)
  label_row : int option;  (** {!Sv_readers.Language_list.label_row}. *)
  look_picker : bool;  (** {!Sv_readers.New_game_screens.look_picker_shown}. *)
  look : int option;  (** {!Sv_readers.New_game_screens.highlighted_look}. *)
  keyboard_cursor : Switch.Code_keyboard.key option;
      (** {!Switch.Code_keyboard.cursor}. *)
  text_pixels : int;  (** {!Switch.Keyboard_typing.text_pixels}. *)
  ready_row : int option;  (** {!Sv_readers.New_game_screens.ready_row}. *)
}
(** What one frame shows, each reader's answer. *)

val nothing : screen
(** A screen on which nothing reads. *)

type game_steps = {
  read_screen : unit -> screen;
      (** Read the screen once the inputs are done. *)
  submit : Wire.command list -> unit;
      (** Send inputs and return once they are done. *)
  launch : unit -> (unit, string) result;
      (** From HOME: close the running game, if any, and start Violet. *)
  now : unit -> float;  (** The daemon's clock, in ms. *)
  log : string -> unit;  (** A line for the story log. *)
}
(** What the new-game sequence reads and does on the console. *)

val run :
  game_steps ->
  Sv_actions.New_game_choices.t ->
  (unit, Engine_run.Failure.cause) result
(** [Error] [new_game_refused] (repeats) when the choices cannot be played or
    HOME is not on screen (one B pressed); [new_game_failed] when the launch
    fails, a screen does not show, a highlight does not reach the choice or the
    name does not type. *)
