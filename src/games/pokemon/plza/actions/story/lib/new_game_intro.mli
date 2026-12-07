(** 00.00-new-game (the fork's 01.00a): from the Switch HOME with no PLZA save,
    a new game up to "Confirm Choices", confirming nothing; ported from
    PokemonLZA_AutoStoryNewGame.cpp and PokemonLZA_AutoStoryLaunch.cpp. A
    refusal or failure ends with {!New_game_choices.by_hand_hint}.

    Where it differs: the keyboard's "0/N" counter is not read (OCR), the
    language's limit holds; Korean is refused; no debug captures; the launch is
    the caller's ([launch]), matching PLZA's tile by a template, not OCR. *)

type game_steps = {
  read_screen : unit -> New_game_screen.t;
      (** Read the screen once the inputs are done. *)
  submit : Wire.command list -> unit;
      (** Send inputs and return once they are done. *)
  launch : unit -> (unit, string) result;
      (** From HOME: close the running game, if any, and start PLZA, up to its
          launch's black. *)
  now : unit -> float;  (** The daemon's clock, in ms. *)
  log : string -> unit;
      (** A line for the story log: each screen reached and each choice made. *)
}
(** What 00.00-new-game reads and does on the console. *)

val run : game_steps -> New_game_choices.t -> Steps.outcome
(** [Error] [new_game_refused] (repeats) when the choices cannot be played
    (before any press) or HOME is not on screen (one B pressed);
    [new_game_failed] when the launch fails, a screen does not show, a highlight
    does not reach the choice, or the name does not type. *)
