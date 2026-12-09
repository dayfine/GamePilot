(** Back to the overworld by B: the fork's [mash_until_overworld]
    (AutoStory/PokemonFRLG_AutoStoryActions.cpp), and the plan's
    [close_trainer_card] game action made of it, the fork's [close_trainer_card]
    (AutoStory/PokemonFRLG_AutoStoryRngReturns.cpp). Unlike the fork, HOME is
    not read and [advance_text]'s YES/NO and battle branches are left out: no
    question or battle follows a Trainer Card. *)

val timeout_ms : float
(** 20 s. *)

val mash_until_overworld : log:(string -> unit) -> unit -> unit
(** Raises {!Menu_input.Action_failed} [not_closed] when the overworld is not
    back within {!timeout_ms}. *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** [close_trainer_card], no args. *)
