(** The action an event plays in the run's game ([--options game]): a
    {!Sv_rules.Action.By_game}'s own for that game, any other action itself. *)

val for_game :
  Sv_actions.Game_choice.t -> Sv_rules.Action.t -> Sv_rules.Action.t
(** The action [game] plays. *)

val for_run :
  Run_options.t -> Sv_rules.Action.t -> (Sv_rules.Action.t, string) result
(** {!for_game} for the run's [--options game]; [Error] on a game the option
    refuses. *)

val is_walk : Sv_rules.Action.t -> bool
(** Whether the action is a [walk], in either game for a [by_game]: the runner
    tracks how the player travels across walks. *)
