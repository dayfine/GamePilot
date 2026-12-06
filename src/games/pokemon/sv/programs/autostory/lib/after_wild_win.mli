(** What follows a won wild battle on the walk's screen: the lead may evolve, or
    a level-up may offer a move, in a dialog box over the overworld whose
    minimap stays on, so a walk takes it for the overworld (02.25 testing-4,
    console A, 2026-12-06, Scarlet: Crocalor began to evolve after a wild win
    and the ride held into the dialog five times). B goes through it and
    declines a new move; it cancels an evolution only when pressed during the
    animation, and one that plays out under a camera turn finishes (02.25
    testing-10: Skeledirge). Either way the starter keeps Tackle in move slot 2,
    which {!Walk_wild_battle}'s trapped fight uses. *)

type game_steps = {
  read_screen : unit -> Story_walk.screen;  (** Dialog box and overworld. *)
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
(** Watches for a dialog for [timing.watch_ms] after the win; one is gone
    through with B until the overworld shows with no dialog for
    [timing.quiet_ms]. [after_win_dialog_not_over] past [timing.limit_ms]. *)

val clear_dialog : game_steps -> (unit, Engine_run.Failure.cause) result
(** A dialog box over the overworld seen during a walk that expects no talk: B
    until the overworld shows with no dialog for [timing.quiet_ms]. An evolution
    can start after {!clear}'s watch has ended (02.25 testing-5, 2026-12-06,
    Scarlet: after a 2-turn win and a leg's turn). *)
