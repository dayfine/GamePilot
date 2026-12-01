(** SV AutoStory's checkpoints that walk to someone and talk, as the fork plays
    them: save; for each leg, the camera turned to a bearing ({!Camera_turn}) or
    a new map marker set ({!Phone_map.set_marker}), then the stick up for a
    time, released 400 ms after a turn and 160 ms after a marker; forward until
    a dialog box (20 s at most, {!Story_walk.until_dialog}); A mashed until the
    overworld (360 s at most); the main menu opened, where the fork ends each
    checkpoint (PokemonSV_AutoStoryTools.cpp). *)

type screen = {
  menu_open : bool;
      (** {!Sv_readers.Main_menu.cursor} or {!Sv_readers.Menu_highlight.shown}.
      *)
  yes_no : Sv_readers.Yes_no.t;  (** {!Sv_readers.Yes_no.read}. *)
  dialog : Sv_readers.Dialog_box.t;  (** {!Sv_readers.Dialog_box.read}. *)
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
  map : Sv_readers.Map_screen.t;  (** {!Sv_readers.Map_screen.read}. *)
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

(** One leg of a walk: the player turned, then the stick up for [walk_ms] (0 for
    none). *)
type leg =
  | Turn of { bearing : float; walk_ms : int }
      (** The camera turned to [bearing], radians from north. *)
  | Marker of { marker : Phone_map.marker; walk_ms : int }
      (** A new map marker set, which turns the player toward it. *)

type route = {
  name : string;  (** Log and failure lines start ["SV <name>: "]. *)
  legs : leg list;
  mode : Story_walk.mode;  (** How it walks until the dialog. *)
  talk : string;  (** Logged at the dialog. *)
  talked : string;  (** Logged back in the overworld. *)
  b_after_a : bool;
      (** B mashed after each 2 s of A until the overworld
          ({!Story_walk.mash_until_overworld}): the talk ends facing someone A
          would talk to again. *)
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

val catch_tutorial : route
(** Checkpoint 006 (PokemonSV_AutoStory_Segment_03.cpp), from 01.05's end (the
    main menu open at the gate): the camera turned to the bearing 1.13, then 6
    s; turned to 0.65; the stick only to Nemona; her catch tutorial and its
    battle with a Lechonk mashed through to the overworld, which may be lost
    (the story goes on). Where it differs: the fork places a map marker with the
    cursor at (-0.688, 0.359) for 480 ms, then one at (-0.141, 0.922) for 480
    ms, and walks the way the camera faces after each. On console A (Scarlet,
    2026-11-30) that passed 1 of 4 runs: the cursor barely moves in 480 ms, so
    the camera's facing after each map varied, and the failing runs walked past
    Nemona. Here the camera turns by the minimap's N, as {!mom_sandwich} does:
    1.13 is the passing run's first walk (N at 65 degrees); its second walk read
    0.23, which from a start a few metres east walked into the cliff right of
    the path to Nemona, so 0.65 turns further left and slides along that cliff
    into the path. The fork also clears the dialog until the battle, presses A
    through the battle ([run_wild_battle_press_A]) until the dialog, and clears
    it until the overworld, each watching for its screen; here A is mashed
    throughout, as in {!nemona_battle} (no battle reader yet), with B after each
    2 s of A: the tutorial ends facing Nemona, whom A talks to again (her offer
    to heal), so the overworld would never show. *)

val run : game_steps -> route -> (unit, Engine_run.Failure.cause) result
(** Play the route from its start to the main menu opened after the talk. *)
