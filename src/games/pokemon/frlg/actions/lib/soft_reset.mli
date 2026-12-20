(** Back to the last save without a save state: FireRed's soft reset (A + B +
    SELECT + START; A + B + Minus + Plus on the Switch's Pro Controller), past
    the title to the load menu, CONTINUE, past the recap, to the overworld in
    control: what the checkpoint runner does on the Switch where mGBA loads a
    save state. Ported from the fork's soft reset (PokemonFRLG_Navigation.cpp)
    with its timings (PokemonFRLG_Settings.cpp), then the settle of its save
    launch (AutoStory/PokemonFRLG_AutoStoryLaunch.cpp), without its random waits
    (an RNG program's). GamePilot's own: {!to_new_game}, to NEW GAME. *)

val combo_hold_ms : int
(** A + B + SELECT + START held 360 ms... *)

val combo_release_ms : int
(** ...then 1440 ms released. *)

val select_mash_ms : int
(** SELECT mashed 5 s after the reset: the intro to the title. *)

val title_mash_ms : int
(** A mashed 1 s at the title... *)

val title_wait_ms : int
(** ...then 5 s for the load menu; the mash and the wait stop when it shows. *)

val menu_settle_ms : int
(** 500 ms for the load menu's animation before CONTINUE. *)

val pick_new_game : unit -> unit
(** On the settled load menu: Down to NEW GAME and A, each with its release. *)

val enter_game_wait_ms : int
(** 3 s for the black screen after CONTINUE to come and go. *)

val recap_mash_ms : int
(** B mashed 3 s over the recap. *)

val attempt : log:(string -> unit) -> unit -> unit
(** One reset, raising {!Menu_input.Action_failed} with [soft_reset_no_menu],
    [soft_reset_not_taken] (a menu or box showed where the title should),
    [soft_reset_no_game] or the settle's cause. No A is pressed on a screen not
    just read as the title or the load menu. Needs {!probes} subscribed. *)

val probes : Wire.probe_spec list
(** The load menu's, the screen facts', the Start menu's and the YES/NO's. *)

val to_new_game : log:(string -> unit) -> unit -> unit
(** One reset to the load menu, then Down and A on NEW GAME: a new game over the
    save, keeping its options. GamePilot's own (the fork's soft reset always
    CONTINUEs). Raises as {!attempt}. Needs {!probes} subscribed. *)

val return_to_save :
  log:(string -> unit) -> unit -> (unit, Pokemon_engine.Failure.cause) result
(** Up to {!attempts} resets; [Error] [soft_reset_failed] (repeats) after the
    last. *)
