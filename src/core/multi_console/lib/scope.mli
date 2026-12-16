(** Cooperative cancellation scopes and cancellation-aware condition waiting.

    A scope propagates cancellation from parent to children without raising
    exceptions, exposes a [stop_requested] predicate for {!Live.with_run_stop},
    and provides a shared timed condition-wait loop for coordination primitives.
*)

type t
(** A cooperative cancellation scope. *)

(** Result of running a body inside a cancellation scope. *)
type 'a outcome =
  | Completed of 'a  (** The body finished without the scope being cancelled. *)
  | Cancelled  (** The scope was cancelled before or during the body. *)

(** Failure returned by a cancellation-aware timed wait. *)
type wait_error =
  | Wait_cancelled of string  (** The scope was cancelled with this reason. *)
  | Timeout  (** The wait deadline elapsed before the condition held. *)

val describe_wait_error : wait_error -> string
(** Human-readable description of a {!wait_error}. *)

val create : ?parent:t -> ?log:Coord_log.recorder -> ?id:string -> unit -> t
(** Creates a scope, optionally linked to [parent] and a {!Coord_log} recorder.
    If [parent] is already cancelled, the new scope starts cancelled. *)

val detach : t -> unit
(** Unsubscribes a child scope from its parent so the parent retains no
    reference after the child finishes. *)

val cancel : ?target_slot:string -> ?at_seq:int -> t -> reason:string -> unit
(** Cancels [t] and all attached children; idempotent after the first call. *)

val is_cancelled : t -> bool
(** [true] once [t] (or an ancestor) has been cancelled. *)

val cancel_reason : t -> string option
(** The reason [t] was cancelled, or [None] while active. *)

val stop_requested : t -> unit -> bool
(** Returns a thunk suitable for [Live.with_run_stop ~requested]. *)

val subscribe : t -> (string -> unit) -> unit -> unit
(** Registers a callback invoked on cancellation and returns an unsubscribe
    thunk. If already cancelled, invokes the callback immediately. *)

val with_cancel : t -> (unit -> 'a) -> 'a outcome
(** Runs [body] under [t], returning [Cancelled] if [t] is cancelled before or
    during [body] and [Completed v] otherwise. *)

val with_child :
  ?log:Coord_log.recorder -> ?id:string -> t -> (t -> 'a) -> 'a outcome
(** Creates a child scope of [t], runs [body] with it, detaches it on exit, and
    returns {!Completed} or {!Cancelled}. *)

val wait_on_cond :
  scope:t ->
  mutex:Mutex.t ->
  cond:Condition.t ->
  timeout_s:float ->
  ?on_tick:(unit -> unit) ->
  ?tick_interval_s:float ->
  check:(unit -> 'a option) ->
  unit ->
  ('a, wait_error) result
(** Waits on [cond] until [check ()] returns [Some v], [scope] is cancelled, or
    [timeout_s] elapses. Calls [on_tick] outside [mutex] every [tick_interval_s]
    seconds while waiting. *)
