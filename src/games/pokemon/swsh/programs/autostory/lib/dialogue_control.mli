(** Open a known SwSh dialogue choice, confirm it, or clear a scene back to free
    control by advancing with B. *)

type screen = {
  question_ready : bool;
      (** The expected question is on screen with its advance arrow or a
          selected Yes, so it is ready to be answered. *)
  yes_selected : bool;
      (** The expected question is on screen with Yes selected. *)
  dialog : bool;  (** Any bottom dialog box is on screen. *)
  main_menu : bool;  (** The red X menu is open. *)
  objective_shown : bool;
      (** The X menu shows the scene's expected objective; always true when the
          scene names no objective. *)
}
(** The observed dialogue state and the scene's optional objective. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  close_menu : unit -> (unit, Engine_run.Failure.cause) result;
}
(** The screen, inputs and clock used by the dialogue steps. *)

val talk_to_choice :
  game_steps ->
  retry_turn:Engine_rules.Stick_leg.t option ->
  (unit, Engine_run.Failure.cause) result
(** Leave the expected question with Yes selected. Retry the interaction from
    the given turn only when the first attempt opened no dialogue at all. *)

val answer_yes : game_steps -> (unit, Engine_run.Failure.cause) result
(** Confirm Yes only if it is selected on the expected question. *)

val scene : game_steps -> (unit, Engine_run.Failure.cause) result
(** Advance the scene with B. Check the requested objective when the X menu can
    open, then close the menu to return to free control. *)
