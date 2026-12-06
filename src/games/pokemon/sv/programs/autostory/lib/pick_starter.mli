(** SV AutoStory's checkpoint 003, as the fork's
    PokemonSV_AutoStory_Segment_01.cpp plays it: save; the camera turned to
    95.29 degrees, the fork's 4.62 rad ({!Sv_walk.Camera_turn}); up the road
    28.8 s and left 240 ms; the camera turned again; forward until Nemona's
    dialog (20 s); A mashed until the overworld shows (360 s at most), before
    the three starters; the stick tilted 640 ms toward the chosen one, A; the
    dialog cleared to the "take it?" prompt, A; cleared to the nickname prompt,
    B mashed 800 ms (no nickname); cleared to the overworld (20 s each), which
    counts once it holds 2 s with no dialog (it shows for a moment between a
    scene's dialogs; the fork stops at the first). Then X every 2 s (at most 10)
    until the auto-heal tutorial card ({!Sv_readers.Tutorial_card}), A at each
    card until none comes for 5 s; the starter's moves 1 and 3 swapped in its
    summary (PokemonSV_AutoStoryTools.cpp's blind presses); B every 3 s until
    the overworld; and the main menu opened, where the fork ends each
    checkpoint.

    Where it differs: a prompt is a dialog box with the Yes/No highlight read
    ({!Sv_readers.Yes_no}) where the fork looks for its gradient arrow. The fork
    checks the swapped move by text recognition and only reports a mismatch;
    this skips the check. *)

type screen = {
  main_menu : int option;  (** {!Sv_readers.Main_menu.cursor}. *)
  menu_lit : bool;  (** {!Sv_readers.Menu_highlight.shown}. *)
  yes_no : Sv_readers.Yes_no.t;  (** {!Sv_readers.Yes_no.read}. *)
  dialog : Sv_readers.Dialog_box.t;  (** {!Sv_readers.Dialog_box.read}. *)
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
  map : Sv_readers.Map_screen.t;  (** {!Sv_readers.Map_screen.read}. *)
  north : float option;  (** {!Sv_readers.Radar_north.read}: the N's angle. *)
  tutorial : bool;  (** {!Sv_readers.Tutorial_card.shown}. *)
}
(** What the checkpoint reads on screen. *)

val nothing : screen
(** No screen read. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  log : string -> unit;
}
(** What the checkpoint reads and does in the game. *)

(** The fork's starter choices ({!Sv_actions.Starter_choice}). *)
type starter = Sv_actions.Starter_choice.t = Sprigatito | Fuecoco | Quaxly

val run : game_steps -> starter -> (unit, Engine_run.Failure.cause) result
(** Play the checkpoint from outside the player's house, where
    01.02-map-tutorial ends, to the main menu opened with the starter in the
    party. *)
