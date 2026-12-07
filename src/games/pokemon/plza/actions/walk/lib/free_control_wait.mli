(** Waits until the player has free control before a walk starts. Ported from
    [PokemonLZA_AutoStoryWalks.cpp], over the screen poll {!Switch.Screen_poll}
    and the two timers of [Pokemon/AutoStory/Engine/Pokemon_ScreenTimers.h].
    Control is free on two reads in a row of the party bar or the controls hint
    with nothing over them, or an A prompt held 1 s with nothing busy; after 10
    s with nothing busy and no sign of control it is taken as free, as the C++
    has it. 30 s without free control is the timeout. *)

type game_steps = {
  read_screen : unit -> Walk_screen.t;
      (** Read the screen once the inputs are done. *)
  wait : int -> unit;  (** Wait that many ms. *)
  log : string -> unit;
}
(** What the wait reads and does in the game. *)

val screen_game_steps :
  submit:(Wire.command -> unit) ->
  read_screen:(unit -> Walk_screen.t) ->
  log:(string -> unit) ->
  game_steps
(** The steps of a walk, its waits sent as inputs. *)

val wait : game_steps -> string -> (unit, Engine_run.Failure.cause) result
(** [wait steps walk]: [Ok] once control is free; [walk_not_free] after 30 s
    without it (naming what was last busy), or [game_not_running] (which
    repeats) on the HOME menu. [walk] names the walk in the log. *)
