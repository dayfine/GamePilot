(** Hear the Scientist's explanation and see Peony leave for the Max Lair. *)

type screen = {
  explanation_question : bool;
  advance_arrow : bool;
  yes_selected : bool;
  dialog : bool;
  main_menu : bool;
  adventure_objective : bool;
}
(** Observations from the explanation scene and the X menu. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  close_menu : unit -> (unit, Engine_run.Failure.cause) result;
}
(** Screen reads, controller input, clock and menu closure for the scene. *)

val run : game_steps -> (unit, Engine_run.Failure.cause) result
(** Confirms Yes on the explanation prompt, advances the scene, and verifies the
    new objective in the X menu before returning to free control. *)
