(** Single-assignment typed inter-slot handoff.

    A producer fills the ivar once (for example, a raid link code) and one or
    more consumers await its value with {!Scope} cancellation and timeout
    support. *)

type 'a t
(** A single-assignment cell shared across console slots. *)

val create : ?log:Coord_log.recorder -> ?name:string -> unit -> 'a t
(** Creates an empty ivar, optionally recording fills to [log]. *)

val fill : ?summary:('a -> string) -> 'a t -> 'a -> (unit, string) result
(** Sets the value and wakes all waiters. Returns [Error] if already filled. *)

val peek : 'a t -> 'a option
(** Returns the value if already filled, without blocking. *)

val await :
  scope:Scope.t -> timeout_s:float -> 'a t -> ('a, Scope.wait_error) result
(** Waits until the ivar is filled, [scope] is cancelled, or [timeout_s]
    elapses. *)
