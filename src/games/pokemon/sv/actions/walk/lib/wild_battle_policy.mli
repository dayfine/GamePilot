(** What a walk does with a wild battle that interrupts it, by its plan's
    {!Sv_rules.Walk_args.wild}: fights it or runs from it. A wild Pokémon run
    from stays beside the player and starts the next battle, so running again
    there loops: a battle that begins within [refight_window_ms] (15 s) of the
    last run is fought instead. GamePilot's own. *)

type game_steps = {
  fight :
    move:int option ->
    (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result;
      (** Fights the battle on screen, starting on move slot [move]. *)
  flee : unit -> (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result;
      (** Runs from the battle on screen ({!Wild_flee.flee}). *)
  last_flee : unit -> float option;
      (** When this checkpoint run last ran from a wild battle, on [now]'s
          clock; [None] before its first run. Kept by the checkpoint run, so it
          carries from one walk event to the next and no further. *)
  record_flee : float -> unit;  (** Keeps that time for [last_flee]. *)
  now : unit -> float;
  log : string -> unit;
}
(** What {!meet} reads and does in the game. *)

val meet :
  game_steps ->
  Sv_rules.Walk_args.wild ->
  (Sv_actions.Walk_interrupt.t, Engine_run.Failure.cause) result
(** The battle on screen, ended as the walk's policy says: [Fight] fights on its
    move; [Flee] runs and records the run when it got away, or fights on the
    cursor's move soon after the last run; [Abort] runs, then fails with
    [wild_displaced]. *)
