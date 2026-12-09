(** FireRed's new game, from the title screen with no save to the bedroom: the
    plan's [new_game] event. Ported from the fork's [NewGameIntro] and
    [play_new_game_intro] (AutoStory/PokemonFRLG_AutoStoryActions.cpp) with its
    timings. Unlike the fork, it plays only as the boy with the default name:
    the GIRL pick, a typed name and the stop for SID Helper are not ported. *)

(** What the intro reads on a naming screen. *)
type screen =
  | Keyboard  (** the naming screen *)
  | Rival_list of int  (** the rival's name list, its arrow on this row *)
  | Other  (** neither *)

(** What the intro does with a naming screen, by the keyboards already seen. *)
type name_step =
  | Player_keyboard  (** the player's keyboard: confirm the empty name *)
  | Rival_keyboard  (** the list was missed: the keyboard came instead *)
  | Rival_preset of int  (** the list, its arrow on this row *)
  | None_  (** nothing to do on a naming screen *)

val name_step : screen -> keyboards_seen:int -> presets_picked:int -> name_step
(** The fork's [intro_name_step]: the first keyboard is the player's, a later
    one the rival's; the list only after the player's keyboard, and only
    {!rival_preset_tries} times. *)

val rival_preset_tries : int
(** 3. *)

val probes : Wire.probe_spec list
(** The Yes/No arrows, the naming screen's, the rival list's, the screen facts'
    and the Start menu's. *)

val play :
  log:(string -> unit) -> unit -> (unit, Pokemon_engine.Failure.cause) result
(** From the title screen of a game with no save. Fails as [new_game_no_message]
    (no message after 80 A on the title) or [new_game_timeout] (10 minutes
    without the bedroom). *)
