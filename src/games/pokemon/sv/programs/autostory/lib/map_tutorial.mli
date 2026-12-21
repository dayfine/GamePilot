(** SV AutoStory's house-and-map-tutorial sequence, ported from
    PokemonSV_AutoStory_Segment_01.cpp, PokemonSV_AutoStoryTools.cpp and
    PokemonSV_MenuNavigation.cpp: save, walk through the house scenes, dress up,
    receive the Rotom Phone, clear the map tutorial and fix the map view, then
    return to the overworld.

    Where it differs: a walk's hold ({!Sv_walk.Story_walk.until_dialog}) also
    stops when the minimap shows, and map tutorial pages are distinguished from
    the rotating map ({!Sv_readers.Map_screen}). *)

type screen = {
  main_menu : int option;  (** {!Sv_readers.Main_menu.cursor}. *)
  yes_no : Sv_readers.Yes_no.t;  (** {!Sv_readers.Yes_no.read}. *)
  dialog : Sv_readers.Dialog_box.t;  (** {!Sv_readers.Dialog_box.read}. *)
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
  white_a : bool;  (** {!Sv_readers.White_a_button.shown}. *)
  map : Sv_readers.Map_screen.t;  (** {!Sv_readers.Map_screen.read}. *)
}
(** What the checkpoint reads on screen. *)

val nothing : screen
(** No screen read. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Sv_actions.Story_input.submit;
  race : Wire.command list -> stop:(screen -> bool) -> bool;
      (** The inputs run until [stop] reads on a frame: [true] when it did. *)
  now : unit -> float;  (** The daemon's clock, ms. *)
  log : string -> unit;
}
(** What the checkpoint reads and does in the game. *)

val run : game_steps -> (unit, Engine_run.Failure.cause) result
(** Play from the bedroom to the overworld outside the house with the map
    tutorial cleared. *)
