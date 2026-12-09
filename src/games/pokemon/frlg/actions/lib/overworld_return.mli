(** Back to the overworld by B: the fork's [mash_until_overworld]
    (AutoStory/PokemonFRLG_AutoStoryActions.cpp, [frlg/lean]), B five times,
    then START to see whether the START menu opens (the overworld, which B
    closes again), for up to 20 s; and the plan's [close_trainer_card] game
    action made of it, the fork's [close_trainer_card]
    (AutoStory/PokemonFRLG_AutoStoryRngReturns.cpp): back from the Trainer Card
    SID Helper leaves open over the START menu, or from the overworld itself
    (nothing to close).

    Where it differs: HOME is not read (GamePilot's runs hand nothing to SID
    Helper, which may stop on HOME), and the YES/NO and battle branches of the
    fork's [advance_text] are left out: no question or battle follows a Trainer
    Card. *)

val timeout_ms : float
(** 20 s. *)

val mash_until_overworld : log:(string -> unit) -> unit -> unit
(** Raises {!Menu_input.Action_failed} [not_closed] when the overworld is not
    back within {!timeout_ms}. *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** [close_trainer_card], no args. *)
