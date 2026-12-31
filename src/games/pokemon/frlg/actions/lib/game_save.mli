(** The in-game save from the overworld: START, SAVE, then each screen after the
    first YES/NO as {!Save_dialog} says until the overworld is back, saved.
    Ported from the fork's save and its dialog loop
    (AutoStory/PokemonFRLG_AutoStoryActions.cpp, [frlg/lean]) with its timings.
    Where it differs: the save card's place is not read (no OCR here); the
    runner's start check after the next reload compares the place instead
    ({!Frlg_readers.Start_frame}). *)

val yes_no_timeout_ms : int
(** 5 s for the first YES/NO after SAVE. *)

val save_timeout_ms : int
(** 30 s from it to the overworld, as the fork waits. *)

val poll_ms : int
(** 300 ms between looks, as the fork's. *)

val classify : Effects.measurements -> Save_dialog.screen
(** The save's screen, told as the fork tells it: the YES/NO first, then the
    Start menu (it can show a help box under it), a page with the arrow, a text
    box. *)

val overworld_shows : unit -> bool
(** The fork's [overworld_shows]: START, and when the Start menu opens (the
    overworld), B closes it again. Needs {!Frlg_readers.Start_menu.probes}. *)

val save : log:(string -> unit) -> unit -> unit
(** SAVE found by its name, each A after it pressed on a screen just read, with
    {!Frlg_readers.Dialog.yes_no_probes} subscribed. Raises
    {!Menu_input.Action_failed}: [no_start_menu], [save_not_on_menu],
    [save_no_question], [save_cancelled], [save_error] or [save_timeout]. *)

val save_game :
  log:(string -> unit) -> unit -> (unit, Pokemon_engine.Failure.cause) result
(** {!save} under {!Menu_input.run}. *)
