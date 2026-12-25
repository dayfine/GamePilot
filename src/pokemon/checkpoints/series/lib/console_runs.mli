(** What the checkpoint runner does around a run on a console (the Switch),
    where there are no save states and the game's own save is the start. A
    failed or stopped run never saves. On mGBA only the in-game save after a
    pass is kept ({!after_emulator_run}). The fork's AutoStory does the same per
    checkpoint ([frlg_save_policy], [StoryGame::reload] in
    PokemonFRLG_AutoStory.cpp). *)

open Pokemon_engine

type outcome =
  | Passed
  | Failed_event  (** An event failed. *)
  | Failed_end_check
      (** Every event passed, but the end position or a postcondition did not.
      *)
  | Stopped  (** Stop was pressed on the watch page. *)
  | Needs_takeover
      (** A failure with {!Pokemon_engine.needs_takeover_code}: a shiny in
          battle the program could not catch, or one caught that no save covers
          yet, the game suspended on HOME. Nothing after it resets, reloads or
          saves. *)

type step =
  | Return_to_save  (** Soft reset to the last save. *)
  | Save_in_game
  | Keep_start_frame  (** The frame now, as the next checkpoint's start. *)

val before_run : already_at_start:bool -> step list
(** [Return_to_save] unless [already_at_start] is [true] (continuing from a pass
    in the same series, {!Engine_series.Series_chain.already_at_start}); the
    start check always follows. *)

val after_run : save_after_pass:bool -> outcome -> step list
(** A pass saves in the game (when the series saves after a pass) and keeps its
    end as the next start's frame; a failure returns to the last save, for a
    rerun; a stopped run, or one left for a person, stays where it stopped. *)

val after_emulator_run :
  save_after_pass:bool -> partial:bool -> outcome -> step list
(** On an emulator with save states (mGBA): only a whole run that passed saves
    in the game (when the series saves after a pass), so the next checkpoint's
    start state holds that save as the Switch's would. A partial run
    ([--from-event]) never saves. *)

val outcome_of_failure : Failure.reason -> outcome
(** [Not_at_end] and [Unmet_postconditions] are end checks; a handler's
    {!Pokemon_engine.needs_takeover_code}, [Needs_takeover]; the rest, events.
*)

val step_name : step -> string
val outcome_name : outcome -> string
