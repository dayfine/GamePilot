(** What the caller of a run adds to FireRed's game: its own actions, and to be
    told of the plan's own saves. *)

open Pokemon_engine

val add :
  ?on_saved:(Pose.observed option -> unit) ->
  unsaved_shiny:Frlg_actions.Unsaved_shiny.t ->
  actions:(string * Game.game_action) list ->
  Game.t ->
  Game.t
(** The game with [actions] before its own (a shadow plan's). [on_saved] hears
    each [save_game] action or [save] event that saved, with where the game then
    reckons the player ([None]: unknown); not a save made inside an RNG action.
    Such a save clears [unsaved_shiny] too. *)
