(** A state machine for screens we wait on (battle ends, fades, talks), where
    the game drives transitions and the runner watches, holds, and optionally
    advances until a verdict or timeout (design: [docs/design/Screen-Graph.md]).

    Game-agnostic: each game declares its states, classified sights, outgoing
    edges, and verdicts. {!check} validates structural invariants before a run.
*)

(** What happens once an edge's sight has held. *)
type ('state, 'verdict) target =
  | Goto of 'state  (** Enter the next state, logging the transition. *)
  | Finish of 'verdict  (** End the watch with this verdict. *)

(** How long a sight must read steadily before an edge fires. *)
type hold =
  | Immediate  (** Fires on the first frame matching the edge. *)
  | Hold_ms of {
      duration_ms : float;  (** Required continuous hold duration in ms. *)
      poll_ms : int;
          (** Poll interval while holding (0 when frame reads block); no advance
              input is sent while holding. *)
    }  (** Must read steadily for [duration_ms] before firing. *)

type ('state, 'sight, 'verdict) edge = {
  when_sight : 'sight -> bool;
      (** Predicate selecting which sights match this edge. *)
  hold : hold;  (** Hold requirement before the edge fires. *)
  target : ('state, 'verdict) target;
      (** Next state or terminal verdict once the edge fires. *)
  after_ms : int;  (** Settle wait in ms after the edge fires (0 for none). *)
  log : string option;
      (** Optional log line when the edge fires; defaults to state names on
          {!Goto}. *)
}
(** One game-driven transition out of a state. *)

(** Result of a custom {!Step} advance action. *)
type 'verdict step_outcome =
  | Continue  (** Wait the state's [poll_ms] and keep watching. *)
  | Immediate_recheck  (** Re-read the screen immediately without waiting. *)
  | Stop of 'verdict  (** End the watch immediately with this verdict. *)

(** What the runner does on a poll where no outgoing edge matches. *)
type 'verdict advance =
  | Wait  (** Send nothing; wait the state's [poll_ms]. *)
  | Press of Wire.command list
      (** Send these commands, then wait the state's [poll_ms]. *)
  | Step of (poll:int -> 'verdict step_outcome)
      (** Run a game-specific check or press; [poll] counts polls in this state
          from 1. *)

type ('state, 'sight, 'verdict) node = {
  edges : ('state, 'sight, 'verdict) edge list;
      (** Outgoing edges, checked in order on each read. *)
  advance : 'verdict advance;  (** Action when no edge matches. *)
  poll_ms : int;
      (** Wait in ms between non-matching polls (0 when frame reads block). *)
}
(** Transitions and waiting policy for one state. *)

type ('state, 'sight, 'verdict) t = {
  name : string;  (** Graph name for logs and {!check} errors. *)
  probes : Wire.probe_spec list;  (** Probes required by [classify]. *)
  classify : Wire.frame -> 'sight;  (** Classify a frame into a sight. *)
  initial : 'state;  (** Starting state. *)
  states : 'state list;  (** Every valid state, checked by {!check}. *)
  node : 'state -> ('state, 'sight, 'verdict) node;
      (** Node definition for each state. *)
  timeout_ms : float;  (** Overall watch timeout in ms. *)
  on_timeout : 'state -> 'verdict;
      (** Verdict when [timeout_ms] elapses in a state. *)
  show : 'state -> string;  (** Human-readable state name. *)
}
(** A declared watch graph. *)

val edge :
  ?hold:hold ->
  ?after_ms:int ->
  ?log:string ->
  ('sight -> bool) ->
  ('state, 'verdict) target ->
  ('state, 'sight, 'verdict) edge
(** Build an edge with defaults [hold = Immediate], [after_ms = 0],
    [log = None]. *)

val check : ('state, 'sight, 'verdict) t -> (unit, string) result
(** Validate structural invariants: [timeout_ms > 0.], [initial] is in [states],
    every {!Goto} target is in [states], every hold duration and poll interval
    is non-negative, and every state can reach a {!Finish} edge. *)
