(** A plan's [mash_until_prompt]: A on each finished dialog line until a choice
    prompt shows, as the fork's [clear_dialog] with
    [ClearDialogMode::STOP_PROMPT] (Programs/PokemonSV_WorldNavigation.cpp)
    before each of the Treasure Eatery's menus
    (PokemonSV_AutoStory_Segment_26.cpp, checkpoint 62).

    Where it differs: the fork's PromptDialogDetector finds the dialog box and
    the choice list's gradient arrow; GamePilot has no reader for that arrow
    yet, so a prompt is told by {!Sv_readers.Dialog_box} alone: a box that keeps
    no advance arrow ([Printing]) for [settle_ms] (a line prints in well under
    that; a prompt's box never shows the arrow). A is pressed only on a box with
    its arrow ([Finished]), never on a prompt, so the mash cannot pick a choice.
*)

type game_steps = {
  read_dialog : unit -> Sv_readers.Dialog_box.t;
      (** The dialog box on a fresh frame. *)
  press_a : unit -> unit;  (** One press of A and its wait. *)
  wait : int -> unit;  (** Nothing pressed for that many ms. *)
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of that kind with that text, as the checkpoint words it. *)
}
(** What the mash reads and does in the game. *)

val poll_ms : int
(** 250: the wait between two reads while no A is pressed. *)

val run :
  game_steps ->
  settle_ms:int ->
  limit_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** A on each finished line until a box has stayed without its arrow for
    [settle_ms]; [Ok] then. A line with its arrow, or no box, starts the
    arrowless time again. Fails with ["prompt_failed"] after [limit_ms]. *)
