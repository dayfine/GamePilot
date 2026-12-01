(** What the checkpoint runner does around a run: on a console, where there are
    no save states (the Switch), the game's own save is the start. Before a run
    it returns to the last save unless the console is already at the start
    (continuing directly from a passing checkpoint or round in the same series,
    {!Engine_series.Series_chain.already_at_start}), then checks the start;
    after it, a run that passed, its end checks included, is saved in the game
    (when the series saves after a pass) and its end kept as the next start's
    frame; a run that failed returns to the last save, so the console is left at
    the checkpoint's start for a rerun once the code is fixed; a run stopped
    from the watch page, or left for a person to take over (a shiny in battle),
    is left where it stopped. A failed or stopped run never saves. On mGBA, with
    save states, only the in-game save after a pass is kept
    ({!after_emulator_run}).

    The fork's AutoStory on the console does the same per checkpoint: its
    [frlg_save_policy] saves after a passing checkpoint and its
    [StoryGame::reload] reloads the save after a failure
    (PokemonFRLG_AutoStory.cpp, [frlg/lean]). *)

open Pokemon_engine

type outcome =
  | Passed
  | Failed_event  (** An event failed. *)
  | Failed_end_check
      (** Every event passed, but the end position or a postcondition did not.
      *)
  | Stopped  (** Stop was pressed on the watch page. *)
  | Needs_takeover
      (** A handler failed with {!Pokemon_engine.needs_takeover_code}: a shiny
          in battle the program could not catch, the game suspended on HOME.
          Nothing after it resets, reloads or saves. *)

type step =
  | Return_to_save  (** Soft reset to the last save. *)
  | Save_in_game
  | Keep_start_frame  (** The frame now, as the next checkpoint's start. *)

val before_run : already_at_start:bool -> step list
(** [Return_to_save] unless [already_at_start] is [true]; the start check always
    follows. *)

val after_run : save_after_pass:bool -> outcome -> step list

val after_emulator_run :
  save_after_pass:bool -> partial:bool -> outcome -> step list
(** On an emulator with save states (mGBA): a whole run that passed is saved in
    the game (when the series saves after a pass, the default), so its end
    state, the next checkpoint's start, holds that save as the Switch's would.
    Nothing else: a failed run leaves its own state and the next attempt loads
    its start state; a partial run ([--from-event]) never saves. *)

val outcome_of_failure : Failure.reason -> outcome
(** [Not_at_end] and [Unmet_postconditions] are end checks; a handler's
    {!Pokemon_engine.needs_takeover_code}, [Needs_takeover]; the rest, events.
*)

val step_name : step -> string
val outcome_name : outcome -> string
