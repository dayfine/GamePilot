(** The game's {!Pacing.steps}, as the fork's ConsolePatchSteps and
    ConsoleCaptureActions::find_encounter()
    (Programs/AutoStory/PokemonFRLG_AutoStoryCaptureConsole) press and read: a
    step is step_once() (Programs/AutoStory/PokemonFRLG_AutoStoryActions),
    watched for a battle's flash or wipe ({!Frlg_overworld.Battle_flash}).
    Unlike the fork, a trainer who speaks fails the search ([pace_trainer]) and
    no debug image is saved. *)

val walk_flash_from_ms : turned:bool -> float
(** A battle's flash this long or more after a step's first press came from the
    step's walk; a sooner one from its turn, if it had one. *)

val overworld_shows : unit -> bool
(** The fork's overworld_shows(): START opens the Start menu only on the
    overworld, and B closes it again. *)

val find_encounter :
  log:(string -> unit) ->
  pace:Grid_geometry.Direction.t ->
  Pacing.spot ref ->
  bool
(** From the overworld, in the patch, from [spot] (which the search updates, so
    the next one starts where this one left the player): steps until a wild
    battle starts, {!Pacing.max_steps} at most; {!overworld_shows} tells a
    battle that ended from one still showing. *)
