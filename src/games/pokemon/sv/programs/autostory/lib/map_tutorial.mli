(** SV AutoStory's checkpoint 002, the fork's [checkpoint_02]
    ([PokemonSV_AutoStory_Segment_01.cpp]): save ({!Tutorial_save}); down the
    stairs, where the Skwovet stops the player; to the kitchen, talk with Mom;
    to the front door, talk with Clavell; upstairs to dress up (A mashed 20 s);
    to the living room, talk with Clavell; outside, take the Rotom Phone; open
    the map, clear its tutorial and fix its view; close the phone. Each walk is
    the fork's timed stick tilts, then a tilt held until a dialog box shows
    ([walk_forward_until_dialog], at most 60 s), then its [clear_dialog]: A at
    each advance arrow until none comes for 5 s (10 s in the living room), or
    outside until the overworld shows after a dialog, A also at the received
    item's white A button (60 s with neither: [dialog_failed]).

    Where it differs: the walk is read between 500 ms tilts, not by a watcher
    under one long tilt. Opening the map ([open_map_from_overworld]) presses A
    on a tutorial page and the right stick's click on the rotating map until the
    fixed view shows ({!Sv_readers.Map_screen}), each map read acted on only
    once it holds 2 s (the opening animation reads as the fixed view before the
    tutorial comes up); the fork presses both on any rotating map, which it
    cannot tell from the tutorial. As the fork's, its wait presses B at an
    advance arrow and A at a prompt (the phone's scene shows the overworld
    between its dialogs), and also A at the item card's white A button. Leaving
    the phone ([leave_phone_to_overworld]) is Y every 8 s, at most 10, until the
    overworld, as the fork's. *)

type screen = {
  main_menu : int option;  (** {!Sv_readers.Main_menu.cursor}. *)
  yes : bool option;  (** {!Sv_readers.Yes_no.yes_highlighted}. *)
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
  submit : Story_input.submit;
  now : unit -> float;  (** The daemon's clock, ms. *)
  log : string -> unit;
}
(** What the checkpoint reads and does in the game. *)

val run : game_steps -> (unit, Engine_run.Failure.cause) result
(** Play the checkpoint from the bedroom, where 001-settings ends, to the
    overworld outside the house with the map's tutorial cleared. *)
