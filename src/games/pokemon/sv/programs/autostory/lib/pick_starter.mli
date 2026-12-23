(** SV AutoStory's pick-starter sequence, ported from
    PokemonSV_AutoStory_Segment_01.cpp and PokemonSV_AutoStoryTools.cpp: save,
    walk to Nemona's house, pick the chosen starter with no nickname, clear the
    auto-heal tutorial, swap moves 1 and 3 in its summary, and open the main
    menu.

    Where it differs: prompts are read via {!Sv_readers.Yes_no} rather than a
    gradient arrow, overworld must hold before ending dialog waits, and the
    swapped move is not OCR-checked. *)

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
  race : Wire.command list -> stop:(screen -> bool) -> bool;
      (** The inputs run until [stop] reads on a frame: [true] when it did. *)
  now : unit -> float;
  log : string -> unit;
}
(** What the checkpoint reads and does in the game. *)

(** The fork's starter choices ({!Sv_actions.Starter_choice}). *)
type starter = Sv_actions.Starter_choice.t = Sprigatito | Fuecoco | Quaxly

val run : game_steps -> starter -> (unit, Engine_run.Failure.cause) result
(** Play from outside the player's house to the main menu opened with the
    starter in the party. *)
