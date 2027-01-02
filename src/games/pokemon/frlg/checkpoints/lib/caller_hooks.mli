(** What the caller of a run adds to FireRed's game: its own actions, and to be
    told of the plan's own saves. *)

open Pokemon_engine

val add :
  ?on_saved:(Pose.observed option -> unit) ->
  ?on_flag_held:(string -> unit) ->
  actions:(string * Game.game_action) list ->
  Game.t ->
  Game.t
(** The game with [actions] before its own (a shadow plan's). [on_saved] hears
    each [save_game] action or [save] event that saved; [on_flag_held] hears
    each flag whose [flag_holds] check returned [true]. *)
