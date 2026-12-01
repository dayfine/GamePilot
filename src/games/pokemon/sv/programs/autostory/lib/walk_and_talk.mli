(** SV AutoStory's checkpoints that walk to someone and talk, as the fork plays
    them: save; for each leg, the camera turned to a bearing ({!Camera_turn})
    and the stick up for a time, 400 ms released; forward until a dialog box (20
    s at most, {!Story_walk.until_dialog}); A mashed until the overworld (360 s
    at most); the main menu opened, where the fork ends each checkpoint
    (PokemonSV_AutoStoryTools.cpp). *)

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

type leg = {
  bearing : float;  (** The camera's bearing, radians from north. *)
  walk_ms : int;  (** The stick up for this long after; 0 for none. *)
}
(** One leg of a walk: the camera turned, then the stick up. *)

type route = {
  name : string;  (** Log and failure lines start ["SV <name>: "]. *)
  legs : leg list;
  mode : Story_walk.mode;  (** How it walks until the dialog. *)
  talk : string;  (** Logged at the dialog. *)
  talked : string;  (** Logged back in the overworld. *)
}
(** One checkpoint's walk. *)

val nemona_battle : route
(** Checkpoint 004 (PokemonSV_AutoStory_Segment_02.cpp), from 01.03's end (the
    main menu open on the house's lawn): legs 3.72 rad then 3.2 s, 4.55 then 4.8
    s, 5.27; A mashed with the stick to Nemona on the beach; her battle mashed
    through, which may be lost (the story goes on). *)

val mom_sandwich : route
(** Checkpoint 005 (PokemonSV_AutoStory_Segment_03.cpp), from 01.04's end (the
    main menu open on the beach): legs 2.05 rad then 7 s, 1.13; the stick only
    to Mom at the gate, whose talk gives her sandwich. Where it differs: the
    fork's first leg is 1.92, which passes just left of the rock by the stairs
    and from a reloaded save (a few metres east on the court) walked into it on
    2 of 6 runs; 2.05 turns the walk a little further left of it. *)

val run : game_steps -> route -> (unit, Engine_run.Failure.cause) result
(** Play the route from its start to the main menu opened after the talk. *)
