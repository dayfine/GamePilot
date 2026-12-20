(** The runner's steps on a console without save states (the Switch), around
    each run, as Checkpoints_series.Console_runs decides them: back to the last
    save (Frlg_actions.Soft_reset) and the start check
    (Frlg_checkpoints.Start_check) before; after, the in-game save and the next
    start's frame for a pass (Frlg_actions.Game_save), back to the last save for
    a failure. On mGBA only its {!after} runs, for the in-game save after a
    pass. In the effect context. *)

open Pokemon_engine

val start_party :
  roster:string list -> Postconditions.t option -> Postconditions.party option
(** The party a checkpoint starts with: the one the checkpoint before it
    promised, else the roster given with --party (for a series' first
    checkpoint, the series drops the promise when --party is given:
    Checkpoint_series). *)

val starts_new_game : Pokemon_engine.Plan.t -> bool
(** Whether the plan starts a new game (a [new_game] event): its run has no save
    to return to. *)

val before :
  ?new_game:bool ->
  log:(string -> unit) ->
  picture:Wire.box ->
  home_tile:Switch.Home_screen.tile_color option ->
  frame_path:string option ->
  start_path:string option ->
  steps:Checkpoints_series.Console_runs.step list ->
  Postconditions.party option ->
  (unit, string) result
(** With [Return_to_save] in [steps], checks the initial screen and returns to
    the last save (to none for a [new_game]); with none (chained from a pass),
    neither. Always runs the start check against the party and the frame kept at
    [frame_path] or [start_path]. *)

val after :
  log:(string -> unit) ->
  next_frame:string option ->
  Checkpoints_series.Console_runs.step list ->
  (unit, string) result
(** Runs the steps; [Error] when the in-game save failed (no step after it
    runs). *)
