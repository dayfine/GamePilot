(** SV's main menu from the overworld, as 01.03-pick-starter uses it: B back to
    the overworld, X to open the menu, and the fork's swap of the starter's
    moves 1 and 3 through it (PokemonSV_AutoStoryTools.cpp's blind presses in
    the starter's summary). *)

type screen = {
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
  menu_open : bool;
      (** {!Sv_readers.Main_menu.cursor} or {!Sv_readers.Menu_highlight.shown}.
      *)
}
(** What the menu steps read. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of that kind with that text, as the checkpoint words it. *)
  log : string -> unit;
}
(** What the menu steps read and do in the game. *)

val back_to_overworld :
  game_steps -> gap_ms:int -> (unit, Engine_run.Failure.cause) result
(** [gap_ms] first, then B every [gap_ms], at most 10, until the overworld;
    [overworld_failed] after the tenth. *)

val open_menu : game_steps -> (unit, Engine_run.Failure.cause) result
(** X, then the menu open within 10 s; else [menu_failed]. *)

val swap_moves : game_steps -> (unit, Engine_run.Failure.cause) result
(** Back to the overworld (3 s gaps), the menu opened, Left to the party column,
    A, then the fork's presses: A (5 s after), Right to the moves, Y, A on move
    1, Down four times (two to spare for dropped presses), A on move 3; then
    back to the overworld. *)
