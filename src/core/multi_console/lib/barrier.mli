(** Reusable named rendezvous barrier across console slots.

    All participating slots meet at the barrier before proceeding together.
    While waiting, each slot periodically invokes [renew_lease] to suppress
    daemon keep-awake, respects {!Scope} cancellation and timeouts, and poisons
    the barrier on failure so peers unblock instead of hanging. *)

type t
(** A named rendezvous barrier shared by a fixed set of slots. *)

(** Failure returned by {!arrive}. *)
type error =
  | Cancelled of string  (** The caller's scope was cancelled. *)
  | Timeout  (** The wait deadline elapsed before all peers arrived. *)
  | Poisoned of string  (** A peer failed, cancelled, or timed out first. *)
  | Unknown_slot of string  (** The caller's slot is not part of the barrier. *)
  | Already_arrived of string
      (** The caller's slot already arrived in the current round. *)

val describe_error : error -> string
(** Human-readable description of a barrier {!error}. *)

val create :
  ?log:Coord_log.recorder ->
  ?phase:string ->
  ?lease_interval_s:float ->
  slots:string list ->
  unit ->
  (t, string) result
(** Creates a barrier for [slots]. Returns [Error] if [slots] is empty or
    contains duplicate slot names. *)

val poison : t -> reason:string -> unit
(** Marks the barrier as poisoned and wakes all waiting slots; idempotent. *)

val arrive :
  scope:Scope.t ->
  ?renew_lease:(unit -> unit) ->
  slot:string ->
  timeout_s:float ->
  t ->
  (unit, error) result
(** Waits until every slot in [t] arrives in the current round. Calls
    [renew_lease] periodically while blocked and poisons [t] on cancel or
    timeout. *)
