(** The game-agnostic catch loop, driven by a game's {!game_steps}: it reads
    battle events, leaves action-menu choices to {!Catch_policy.decide} and
    forced switch-ins to {!Catch_policy.next_send_in}, and pauses rather than
    risk a flee or stray input. It scores each status turn ({!Status_turn}),
    logs once when no status user is left, lets a revived member
    ({!Catch_state.Revive}) come in again, keeps a refused move
    ({!Move_refused}) out, a blocked one ({!Move_blocked}) blocked while its
    member stays in, and HP seen and hits taken ({!Member_hits}). *)

(** Next observable event in an ongoing wild catch battle. *)
type event =
  | Action_menu of Catch_state.t
      (** Main battle menu is ready with the observed {!Catch_state.t}. *)
  | Forced_switch of { fainted_slot : int }
      (** The active party member fainted and the game requires a replacement.
      *)
  | Caught  (** The wild Pokémon was caught and the battle ended. *)
  | No_balls  (** The Bag has no more of the configured Poké Ball. *)
  | Foe_ended
      (** The wild foe ended the battle (fled, Teleported, Selfdestructed,
          Roared, or fainted to Struggle). FRLG's steps report every battle end
          that follows neither a ball nor a RUN ({!Got_away}) this way, a foe
          fainting to our attack included. *)
  | Foe_fainted
      (** The wild foe fainted (Memento, Explosion, recoil or our attack): the
          battle ended with no catch. Reported only from the battle's end seen,
          never because a ball was thrown; FRLG reports {!Foe_ended}. *)
  | Battle_lost  (** The player's party was defeated. *)
  | Got_away
      (** The battle ended after a {!Catch_state.Run_away}: "Got away safely!".
      *)
  | Unexpected of string
      (** Unrecognized screen or prompt; triggers a safe {!Paused} stop. *)

(** What became of a command {!game_steps.execute} was given. *)
type executed =
  | Done  (** Carried out: the turn is under way. *)
  | Move_refused
      (** A {!Catch_state.Use_move} the game would not use: its PP read 0, or
          confirming it did not start the turn. The steps are back on the action
          menu and no turn was used; the runner lists the move in
          {!Catch_state.t.moves_out} for the rest of the battle. *)
  | Move_blocked
      (** A {!Catch_state.Use_move} the game turned down for now, PP left
          (Taunt): back on the action menu, no turn used. Kept in
          {!Catch_state.t.moves_blocked} until its member leaves the field;
          neither a status use nor a miss. *)
  | Switch_refused
      (** A {!Catch_state.Switch_to} the game turned down: that member cannot
          come in (fainted before the battle, or no energy left). The steps are
          back on the action menu, no turn used; the runner counts the slot as
          fainted for the rest of the battle. *)
  | Not_held
      (** A {!Catch_state.Use_medicine} or {!Catch_state.Revive} whose item the
          Bag turned out to hold none of: back on the action menu, no turn used;
          the steps count none left in {!Catch_state.t.medicines_left}. *)

type game_steps = {
  next_event : unit -> (event, string) result;
      (** Wait for and read the next battle {!event}. *)
  execute : Catch_state.command -> (executed, string) result;
      (** Carry out a chosen {!Catch_state.command} at the action menu. *)
  send_in : int -> (unit, string) result;
      (** Send in the given 1-based party slot at a forced switch-in screen. *)
}
(** Game-specific reads and inputs supplied to {!run}. *)

type summary = {
  turns : int;  (** Number of action-menu commands executed. *)
  balls_thrown : int;  (** Number of Poké Balls thrown. *)
  switches : int;  (** Number of voluntary and forced switches executed. *)
  heals : int;
      (** Number of heals executed ({!Catch_state.Heal_active},
          {!Catch_state.Use_medicine}, {!Catch_state.Revive} or the wall's
          configured [heal_move_slot]). *)
}
(** Counters recorded over a catch attempt. *)

(** Terminal outcome of {!run}. *)
type outcome =
  | Caught of summary  (** Target caught. *)
  | No_balls of summary
      (** Bag ran out of the configured Poké Ball before catching. *)
  | Foe_ended of summary
      (** Wild foe ended the battle (fled or forced battle end; in FRLG also a
          faint, see {!event}). *)
  | Foe_fainted of summary
      (** The wild foe fainted: the target is gone, and the attempt failed. *)
  | Paused of { reason : string; summary : summary }
      (** Stopped safely on a live menu for the player to take over (limit
          reached, unexpected screen, or no healthy send-in left). *)
  | Failed of { reason : string; summary : summary }
      (** Battle lost or a game step returned an error. *)
  | Got_away of {
      summary : summary;
      foe_hp_ratio : float option;
      foe_status : Catch_state.foe_status option;
    }
      (** We ran and got away; the foe's HP and status as read at the action
          menu the last {!Catch_state.Run_away} was chosen at ([None]: unread,
          or none was chosen). *)

val empty_summary : summary
(** Zeroed {!summary} at the start of a catch attempt. *)

val run :
  ?log:(string -> unit) ->
  ?fainted:int list ->
  ?decide:(Catch_state.t -> Catch_state.command) ->
  game_steps ->
  Catch_state.policy ->
  outcome
(** Run the catch loop until a terminal {!outcome}. [fainted] (none by default):
    party slots fainted already, as on a restarted catcher. [decide] (default
    {!Catch_policy.decide} [policy]) chooses at each action menu, e.g. to run
    from a roamer once asleep; [policy] still picks the send-ins. *)
