(** SV AutoStory's checkpoint 004, as the fork's
    PokemonSV_AutoStory_Segment_02.cpp plays it: save; the camera turned to 3.72
    rad ({!Camera_turn}), up 3.2 s; turned to 4.55, up 4.8 s; turned to 5.27;
    forward with A mashed until Nemona's dialog (20 s at most,
    {!Story_walk.until_dialog}); A mashed until the overworld (360 s at most),
    through the battle on the beach, which may be lost (the story goes on); the
    main menu opened, where the fork ends each checkpoint
    (PokemonSV_AutoStoryTools.cpp). Each walk 400 ms released. *)

type screen = {
  menu_open : bool;
      (** {!Sv_readers.Main_menu.cursor} or {!Sv_readers.Menu_highlight.shown}.
      *)
  yes_no : Sv_readers.Yes_no.t;  (** {!Sv_readers.Yes_no.read}. *)
  dialog : Sv_readers.Dialog_box.t;  (** {!Sv_readers.Dialog_box.read}. *)
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
  map : bool;  (** {!Sv_readers.Map_screen.read} other than [Not_shown]. *)
  bearing : float option;  (** {!Sv_readers.Radar_north.read}. *)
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

val run : game_steps -> (unit, Engine_run.Failure.cause) result
(** Play the checkpoint from where 01.03-pick-starter ends (the main menu open
    on the house's lawn, the starter in the party) to the main menu opened after
    the battle. *)
