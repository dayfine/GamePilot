(** What follows a won wild battle: an evolution or a move to learn, and dialog
    boxes over the overworld (whose minimap stays on, so a walk would take them
    for the overworld). Evolutions and moves go to {!Pokemon_battle.Level_up} on
    {!Sv_actions.Battle_level_up_steps}; other dialogs get A, as the fork's
    battles press A (PokemonSV_WorldNavigation.cpp): an evolution after a wild
    win starts in the field with a plain dialog ("Oh!?") that no scene reader
    sees, and B on it would cancel the evolution. The starter keeps Tackle in
    move slot 2, which {!Walk_wild_battle}'s trapped fight uses. *)

type game_steps = {
  read_screen : unit -> Story_walk.screen;  (** Dialog box and overworld. *)
  read_battle_menu : unit -> bool;
      (** A battle menu shows: a crowded cave's next wild battle began, which
          ends the clearing for the walk to fight. *)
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
  watch_ms : int;
      (** How long a dialog is looked for after the win (2 s): a later one shows
          over the overworld, or as an evolution scene, as the walk goes on, and
          {!clear_dialog} or {!answer_shown} takes it there. *)
  talk_watch_ms : int;
      (** The same for a walk that expects a talk (10 s): an evolution's "Oh!?"
          comes 3-6 s after the win, and that walk would take it for its talk.
      *)
  quiet_ms : int;
      (** How long the overworld must show with no dialog to be done (12 s: an
          evolution plays 9 s in the field with none). *)
  limit_ms : int;  (** The most the clearing may take (60 s). *)
}
(** How long the clearing after a win looks and waits. *)

val timing : timing
(** The timings above. *)

val clear :
  game_steps -> expect_talk:bool -> (unit, Engine_run.Failure.cause) result
(** Watches [timing.watch_ms] after the win ([talk_watch_ms] if [expect_talk])
    for an evolution or a dialog, then goes through them until [quiet_ms] of
    quiet overworld. [after_win_dialog_not_over] past [limit_ms];
    [after_win_level_up_failed] when a move's Yes/No does not go. *)

val clear_dialog : game_steps -> (unit, Engine_run.Failure.cause) result
(** A dialog box over the overworld seen during a walk that expects no talk:
    gone through as {!clear} does after its watch, until the overworld shows
    with no dialog for [timing.quiet_ms], for an evolution that starts after
    {!clear}'s watch has ended. *)

val answer_shown : game_steps -> (bool, Engine_run.Failure.cause) result
(** An evolution scene or a move's Yes/No showing now, off the overworld, during
    a walk: answered by {!Pokemon_battle.Level_up} (never B on the scene), then
    gone through as {!clear_dialog} does; [Ok false], with nothing pressed, when
    neither shows. *)

val over : game_steps -> (bool, Engine_run.Failure.cause) result
(** Whether the overworld just seen ends a wild battle: it stays for 1 s, or an
    evolution or a move to learn follows and {!answer_shown} answers it. A fire
    move's flames read as the overworld mid-turn for about 0.5 s. *)
