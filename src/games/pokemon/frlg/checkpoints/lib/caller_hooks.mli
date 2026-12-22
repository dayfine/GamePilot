(** What the caller of a run adds to FireRed's game: its own actions, and to be
    told of the plan's own saves. *)

open Pokemon_engine

val add :
  ?on_saved:(Pose.observed option -> unit) ->
  actions:(string * Game.game_action) list ->
  Game.t ->
  Game.t
(** The game with [actions] before its own (a shadow plan's). [on_saved] is
    called each time a [save_game] action or a [save] event has saved, a
    branch's too, with where the game then reckons the player ([None]: unknown).
    A save that failed is not told, nor one an RNG action makes inside itself
    ([egg_rng]'s at the Day Care). *)
