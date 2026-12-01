(** SV AutoStory's checkpoints that walk to someone and talk, as the fork plays
    them: save; for each leg, the camera turned to a heading ({!Camera_turn})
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
  north : float option;  (** {!Sv_readers.Radar_north.read}: the N's angle. *)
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
  heading_deg : float;
      (** The camera's heading, compass degrees clockwise from north
          ({!Camera_turn.face}). *)
  walk_ms : int;  (** The stick up for this long after; 0 for none. *)
}
(** One leg of a walk: the camera turned, then the stick up. *)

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
    main menu open on the house's lawn): legs 146.86 degrees then 3.2 s, 99.30
    then 4.8 s, 58.05 (the fork's 3.72, 4.55 and 5.27 rad); A mashed with the
    stick to Nemona on the beach; her battle mashed through, which may be lost
    (the story goes on). *)

val mom_sandwich : route
(** Checkpoint 005 (PokemonSV_AutoStory_Segment_03.cpp), from 01.04's end (the
    main menu open on the beach): legs 242.54 degrees then 7 s, 295.26; the
    stick only to Mom at the gate, whose talk gives her sandwich. Where it
    differs: the fork's legs are 1.92 and 1.13 rad (the N's angle: 249.99 and
    295.26 degrees here); its first passes just left of the rock by the stairs
    and from a reloaded save (a few metres east on the court) walked into it on
    2 of 6 runs; 242.54 (2.05 rad) turns the walk a little further left of it.
*)

val catch_tutorial : route
(** Checkpoint 006 (PokemonSV_AutoStory_Segment_03.cpp), from 01.05's end (the
    main menu open at the gate): legs 268.33 degrees then 2.5 s (up the path,
    left of the rock), 311.87 then 3.9 s, 337.08 then 12 s, 282.65 then 3.5 s,
    346.82; the stick only to Nemona; her catch tutorial and its battle with a
    Lechonk mashed through to the overworld, which may be lost (the story goes
    on).

    Where it differs: the fork places a map marker with the cursor at (-0.688,
    0.359) for 480 ms, walks 6 s, places one at (-0.141, 0.922) and walks to
    Nemona, retrying the checkpoint from its save up to 100 times
    ([checkpoint_reattempt_loop]). On console A (Scarlet, 2026-11-30) that
    passed 1 of 4 runs: the cursor barely moves in 480 ms. Camera turns by the
    minimap's N with the fork's two walks (295.26 then 6 s, 346.82) ended in one
    of two places with the same turns and timings: on the path at its bend (then
    the second walk reached Nemona) or a few metres short of it, east by the
    cliff (then it walked into the cliff). So the 337.08 leg uses the cliff as a
    rail: from the eastern place it slides along the cliff and round its corner
    and stops on its far side, by the gap to Nemona, whence 282.65 steps west
    past the bush and 346.82 walks through the gap; from the bend it walks
    straight to Nemona, and the legs left are skipped once her scene starts (a
    dialog, or no overworld). Passed 3 of 3 on Scarlet and 1 of 1 on Violet
    (2026-12-01). The fork also clears the dialog until the battle, presses A
    through the battle ([run_wild_battle_press_A]) until the dialog, and clears
    it until the overworld, each watching for its screen; here A is mashed
    throughout, as in {!nemona_battle} (no battle reader yet), with B after each
    2 s of A: the tutorial ends facing Nemona, whom A talks to again (her offer
    to heal), so the overworld would never show. *)

val run : game_steps -> route -> (unit, Engine_run.Failure.cause) result
(** Play the route from its start to the main menu opened after the talk. Each
    leg after the first is skipped when its scene has already started (a dialog
    box, or no overworld). *)
