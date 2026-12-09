(** FireRed's new game, from the title screen with no save to the bedroom: the
    plan's [new_game] event. Ported from the fork's [NewGameIntro] and
    [play_new_game_intro] (AutoStory/PokemonFRLG_AutoStoryActions.cpp,
    [frlg/lean]) with its timings: A on the title and the controls pages until a
    message box, then A every 1.5 s on any message box whatever it shows (the
    arrow at the end of Oak's lines may be missed); the player's keyboard gets
    the empty name confirmed (START jumps to OK), which the game names by its
    default; the rival's name list gets its first preset name (GREEN in
    FireRed), and a keyboard opened instead gets the empty name too. The bedroom
    is the overworld once no box shows for 3 s.

    Where it differs: it plays as the boy with the default name, the fork's
    choice when its PLAYER_NAME is empty and PLAYER_GENDER is BOY; the GIRL pick
    and a typed name are not ported yet, nor the stop on the player's keyboard
    for SID Helper. The rival's list arrow is read by
    {!Frlg_readers.Rival_name_list}. *)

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
