(** FireRed's new game, from the title screen to the bedroom: the plan's
    [new_game] event. Ported from the fork's [NewGameIntro] and
    [play_new_game_intro] (AutoStory/PokemonFRLG_AutoStoryActions.cpp) with its
    timings. Picks boy or girl ({!gender}, boy by default); the name is the
    game's default or one typed. The fork's stop for SID Helper is
    {!play_to_name_screen}. GamePilot's own, not in the fork: a save's load menu
    on the way is passed by NEW GAME, so a new game can start over a save and
    keep its options ({!over_save}). *)

(** The player character picked on Oak's BOY/GIRL prompt. *)
type gender =
  | Boy  (** BOY (top row, the default). *)
  | Girl  (** GIRL (bottom row). *)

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
  ?name:string ->
  ?gender:gender ->
  log:(string -> unit) ->
  unit ->
  (unit, Pokemon_engine.Failure.cause) result
(** From the title screen (a save's load menu passed by NEW GAME), the player
    named [name] ({!Naming_entry}; the game's default without one) and character
    [gender] (default {!Boy}). Fails as [new_game_no_message] (no message after
    80 A on the title) or [new_game_timeout] (10 minutes without the bedroom).
*)

val play_to_name_screen :
  ?name:string ->
  ?gender:gender ->
  log:(string -> unit) ->
  unit ->
  (unit, Pokemon_engine.Failure.cause) result
(** As {!play}, up to the player's keyboard: [name] typed (else left empty) and
    OK not pressed, for the SID Finder to press it on its own timing. *)

val over_save :
  ?name:string ->
  ?gender:gender ->
  log:(string -> unit) ->
  unit ->
  (unit, Pokemon_engine.Failure.cause) result
(** From a saved game: a soft reset to NEW GAME ({!Soft_reset.to_new_game}),
    then {!play_to_name_screen}. The save's options stay, FAST text among them.
*)

val name_option : string
(** ["player_name"]: the run option naming the player. *)

val name_of_options : Run_options.t -> string option
(** {!name_option}'s value; [None] when unset or empty (the game's default). *)

val gender_option : string
(** ["gender"]: the run option picking [boy] or [girl]. *)

val gender_of_options : Run_options.t -> gender
(** {!gender_option}'s value; {!Boy} unless ["girl"]. *)

val new_game :
  log:(string -> unit) ->
  Run_options.t ->
  (unit, Pokemon_engine.Failure.cause) result
(** {!play} with {!name_of_options}: the plan's [new_game] event. *)

val handlers :
  log:(string -> unit) ->
  options:Run_options.t ->
  (string * Pokemon_engine.Game.game_action) list
(** [new_game_to_name_screen]: {!play_to_name_screen}; [new_game_over_save]:
    {!over_save}; both with {!name_of_options}. *)
