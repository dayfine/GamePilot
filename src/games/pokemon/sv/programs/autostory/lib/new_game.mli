(** 00.00-new-game: from the Switch HOME with no Violet save, a new game up to
    the opening movie. No fork code to port: the fork's SV AutoStory starts
    after the choices (PokemonSV_AutoStory_Segment_00.cpp, "After selecting
    character name, style and the cutscene has started."). PLZA's steps where the
    screens are alike, shared ({!Switch.Menu_input}, {!Switch.Launch_from_home},
    {!Pokemon_new_game.Look_picker}, {!Pokemon_new_game.Name_keyboard}); SV's
    own language list, + and Ready! steps, on SV's screens as console A showed
    them on 2026-11-30:

    + the choices are checked before any press ({!Sv_actions.New_game_choices.problem});
    + HOME must read within 2 s, else B (80 ms, 1 s after) and HOME within 2 s
      more ({!Switch.Launch_from_home});
    + Violet is launched from HOME ([launch]);
    + the language list must show within 60 s (read every 250 ms);
    + on it, at most 24 reads: the target's label is found on a row that is not
      highlighted and the highlight is moved to it one D-pad tap at a time (80
      ms, 600 after); A (80 ms, 500 after) only once the highlight sits on the
      row where the label was last read. A label under the highlight does not
      read, so when it is not seen the highlight steps off (down, up from the
      last row) and the label is read again;
    + the look picker must show within 20 s, then {!Pokemon_new_game.Look_picker}'s
      four columns: at most 24 settled reads (two reads 150 ms apart agreeing), a tilt left while none is lit
      (at most 6), A on the look, else one tilt toward it, column first (full
      tilt 150 ms, 500 after);
    + the name keyboard's cursor must read within 20 s, then 1 s for it to slide
      in ({!Pokemon_new_game.Name_keyboard}); the name is typed
      ({!Switch.Keyboard_typing});
    + + (80 ms, 500 after), at most 3 times, until the ready screen reads within
      5 s of one;
    + on it, Up (80 ms, 500 after) until Ready! is highlighted (at most 3), A,
      and the ready screen must be gone within 10 s: the opening movie has
      started, 00.01-opening-movie's start. *)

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
(** What 00.00-new-game reads and does on the console. *)

val run :
  game_steps ->
  Sv_actions.New_game_choices.t ->
  (unit, Engine_run.Failure.cause) result
(** [Error] [new_game_refused] (repeats) when the choices cannot be played or
    HOME is not on screen (one B pressed); [new_game_failed] when the launch
    fails, a screen does not show, a highlight does not reach the choice or the
    name does not type. *)
