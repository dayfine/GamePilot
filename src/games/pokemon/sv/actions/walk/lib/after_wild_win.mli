(** What follows a won wild battle: a member may evolve, or a level-up may offer
    a move, and a dialog box may show over the overworld whose minimap stays on,
    so a walk would take it for the overworld. An evolution's scene or a move's
    Yes/No is answered by the shared {!Pokemon_battle.Level_up}'s decisions on
    {!Sv_actions.Battle_level_up_steps} (SV's default
    {!Sv_actions.Battle_level_up_steps.policy}: the evolution runs, the move is
    declined); any other dialog box is gone through with B, never while an
    evolution's scene shows, where B would cancel it. The starter keeps Tackle
    in move slot 2, which {!Walk_wild_battle}'s trapped fight uses. *)

type game_steps = {
  read_screen : unit -> Story_walk.screen;  (** Dialog box and overworld. *)
  level_up : Pokemon_battle.Level_up.game_steps;
      (** {!Sv_actions.Live_battle_level_up}: reads the evolution scene and a
          move's Yes/No, and answers them. *)
  submit : Wire.command list -> unit;  (** Send presses and waits. *)
  now : unit -> float;  (** The clock, in ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure with its code and message. *)
  log : string -> unit;  (** Log a progress line. *)
}
(** What clearing after a win reads and does in the game. *)

type timing = {
  watch_ms : int;  (** How long a dialog is looked for after the win (4 s). *)
  quiet_ms : int;
      (** How long the overworld must show with no dialog to be done (3 s). *)
  limit_ms : int;  (** The most the clearing may take (60 s). *)
}
(** How long the clearing after a win looks and waits. *)

val timing : timing
(** The timings above. *)

val clear : game_steps -> (unit, Engine_run.Failure.cause) result
(** Watches for an evolution or a dialog for [timing.watch_ms] after the win;
    then answers evolutions and goes through dialogs (above) until the overworld
    shows with no dialog for [timing.quiet_ms]. [after_win_dialog_not_over] past
    [timing.limit_ms]; [after_win_level_up_failed] when the level-up's answer
    fails (a move's Yes/No that does not go). *)

val clear_dialog : game_steps -> (unit, Engine_run.Failure.cause) result
(** A dialog box over the overworld seen during a walk that expects no talk:
    gone through as {!clear} does after its watch, until the overworld shows
    with no dialog for [timing.quiet_ms], for an evolution that starts after
    {!clear}'s watch has ended. *)
