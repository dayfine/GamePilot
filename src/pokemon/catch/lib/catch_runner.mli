(** Game-agnostic catch loop driven by a game's {!game_steps}.

    Reads battle events from {!game_steps.next_event}, merges tracked fainted
    party slots into each action-menu {!Catch_state.t}, delegates action-menu
    decisions to {!Catch_policy.decide} and forced switch-ins to
    {!Catch_policy.next_send_in}, and pauses safely rather than risking a flee
    or uncontrolled input on any unexpected prompt or exhausted limit.

    After each status-move turn it reads the foe's status at the next action
    menu and counts the consecutive turns that left it without one
    ({!Catch_state.t.status_misses}), so the policy can give up a status move
    the foe is immune to.

    A move the game refuses ({!Move_refused}) is kept as out of PP for the rest
    of the battle ({!Catch_state.t.moves_out}), and the policy decides again at
    the next action menu. *)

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
          that does not follow a ball this way, a foe fainting to our attack
          included. *)
  | Foe_fainted
      (** The wild foe fainted (Memento, Healing Wish, Explosion, recoil or our
          attack): the battle ended with no catch. A game reports it only from
          what it saw of the battle's end, never because a ball was thrown.
          BDSP's steps report it (an EXP panel with no caught screen); FRLG's do
          not yet, and report {!Foe_ended} instead. *)
  | Battle_lost  (** The player's party was defeated. *)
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
          {!Catch_state.Use_medicine} or the wall's configured
          [heal_move_slot]). *)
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

val empty_summary : summary
(** Zeroed {!summary} at the start of a catch attempt. *)

val run :
  ?log:(string -> unit) ->
  ?fainted:int list ->
  game_steps ->
  Catch_state.policy ->
  outcome
(** Run the catch loop until a terminal {!outcome} is reached. [fainted] (none
    by default) lists party slots already fainted when the loop starts, as on a
    catcher restarted mid-battle. *)
