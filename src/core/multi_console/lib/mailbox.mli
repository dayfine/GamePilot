(** Typed FIFO inter-slot message queue with cancellation and timeouts.

    Supports multi-round streaming handoffs between console slots while
    recording sends and receives to {!Coord_log}. *)

type 'a t
(** A thread-safe FIFO mailbox shared across console slots. *)

val create : ?log:Coord_log.recorder -> ?name:string -> unit -> 'a t
(** Creates an empty mailbox, optionally recording transfers to [log]. *)

val send : ?summary:('a -> string) -> 'a t -> 'a -> unit
(** Enqueues a value in FIFO order and wakes a waiting receiver. *)

val try_recv : ?slot:string -> 'a t -> 'a option
(** Pops and returns the oldest queued value without blocking, or [None]. *)

val recv :
  scope:Scope.t ->
  ?slot:string ->
  timeout_s:float ->
  'a t ->
  ('a, Scope.wait_error) result
(** Pops the oldest queued value, waiting until one arrives, [scope] is
    cancelled, or [timeout_s] elapses. *)

val length : 'a t -> int
(** Returns the number of queued messages currently waiting to be received. *)
