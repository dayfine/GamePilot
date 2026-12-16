(** Structured multi-console coordination primitives.

    Runs per-slot workers on OS threads with explicit error policies,
    cancellation scopes, rendezvous barriers, typed handoffs, and JSON-lines
    coordination recording. *)

(** How {!run_parallel} reacts when one slot returns [Error]. *)
type policy =
  | Fail_fast  (** Cancel sibling slots immediately on the first error. *)
  | Wait_all  (** Let healthy sibling slots finish and collect all outcomes. *)

type 'a slot_result = {
  slot : string;  (** Slot name in the order passed to {!run_parallel}. *)
  outcome : ('a, string) result;  (** The slot worker's returned result. *)
}
(** Outcome of one slot in a {!run_parallel} phase. *)

val run_parallel :
  ?parent:Scope.t ->
  ?log:Coord_log.recorder ->
  policy:policy ->
  slots:string list ->
  (scope:Scope.t -> slot:string -> ('a, string) result) ->
  'a slot_result list
(** Runs [worker] concurrently on one thread per slot, joins all threads before
    returning, and propagates cancellation under {!Fail_fast}. *)

val all_ok : 'a slot_result list -> ((string * 'a) list, string) result
(** Returns all slot values if every slot succeeded, or a combined error message
    naming each failed slot. *)

module Scope = Scope
(** Cooperative cancellation scopes and timed condition waiting. *)

module Coord_log = Coord_log
(** JSON-lines coordination event recorder and replayer. *)

module Barrier = Barrier
(** Reusable named rendezvous barrier across console slots. *)

module Ivar = Ivar
(** Single-assignment typed inter-slot handoff. *)

module Mailbox = Mailbox
(** Typed FIFO inter-slot message queue. *)
