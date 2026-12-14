(** What {!Catch_runner.run} counts over one battle and feeds back into each
    {!Catch_state.t} it decides on: turns, balls, switches and heals, each
    role's move uses, status misses, moves refused or blocked, members that
    cannot come in, HP seen and hits taken, and the KO risk spent. Moved out of
    [catch_runner.ml] unchanged. *)

type summary = { turns : int; balls_thrown : int; switches : int; heals : int }
(** Counters recorded over a catch attempt ({!Catch_runner.summary}). *)

val empty_summary : summary
(** All zero. *)

type counters = {
  summary : summary;
  setup_uses : int;  (** Setup moves used. *)
  wall_move_heals : int;  (** The wall's heal move used. *)
  status_uses : int;  (** The status setter's moves used. *)
  fallback_status_uses : int;  (** The fallback status setter's moves used. *)
  status_misses : Status_turn.misses;  (** Status moves that did nothing. *)
  last_status_turn : Status_turn.t option;
      (** The status move used last, scored at the next action menu. *)
  refused_slots : int list;  (** Members whose switch in the game refused. *)
  status_gone_noted : bool;  (** "No status user left" was logged. *)
  moves_out : (int * int) list;  (** (slot, move) out of PP. *)
  moves_blocked : (int * int) list;
      (** (slot, move) blocked (Taunt) until the member leaves the field. *)
  status_blocks : int;  (** Status moves blocked so far. *)
  hits : Member_hits.seen;  (** HP seen and the largest hits taken. *)
  ko_risk_spent : float;  (** {!Chip_choice.spend}'s running total. *)
  ran_from : float option * Catch_state.foe_status option;
      (** The foe's HP and status where the last {!Catch_state.Run_away} was
          chosen. *)
}
(** The tally of one battle. *)

val empty_counters : counters
(** Nothing counted yet. *)

val sync_state : Catch_state.t -> int list -> counters -> Catch_state.t
(** The state as read, with the tally's counts and the [fainted] slots merged
    in. *)

val observe_hp : counters -> Catch_state.t -> counters
(** The active member's HP as read: a drop since it was last seen is a hit
    taken. *)

val score_status_turn :
  log:(string -> unit) -> counters -> Catch_state.t -> counters
(** What the last status move did ({!Status_turn.score}). *)

val note_status_gone :
  log:(string -> unit) ->
  Catch_state.policy ->
  Catch_state.t ->
  counters ->
  counters
(** Logs once when the policy's status users are all given up. *)

val refuse_switch : log:(string -> unit) -> counters -> int -> counters
(** A switch the game turned down: that member counts as fainted for the rest of
    the battle. *)

val refuse_move :
  log:(string -> unit) -> Catch_state.t -> counters -> int -> counters
(** A move the game would not use (no PP): out for the rest of the battle. *)

val block_move :
  log:(string -> unit) ->
  Catch_state.policy ->
  Catch_state.t ->
  counters ->
  int ->
  counters
(** A move blocked for now (Taunt): blocked until its member leaves the field.
*)

val done_command :
  log:(string -> unit) ->
  Catch_state.policy ->
  Catch_state.t ->
  int list ->
  counters ->
  Catch_state.command ->
  int list * counters
(** A command the game carried out: counted by its role, heals noted, KO risk
    spent; returns the fainted slots still down and the tally. *)
