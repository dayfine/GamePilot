(** Closed variant for session-boundary failures raised by live and replay
    handlers, so runners get compile-time exhaustiveness without catching
    unexpected programmer errors. *)

(** Every failure mode a live or replay session handler may raise. *)
type t =
  | Disconnected of string
      (** The handler lost its connection or frame stream. *)
  | Stop_requested of string  (** Stop was requested during the run. *)
  | Rpc_error of Wire.error  (** The daemon rejected a JSON-RPC request. *)
  | Protocol_error of string
      (** The daemon sent a malformed or unexpected reply. *)
  | Connect_failed of Unix.error * string
      (** Connecting to the daemon socket failed (Unix error and syscall name).
      *)
  | Divergence of string  (** Replay diverged from the recorded wire log. *)

val catch : (unit -> 'a) -> ('a, t) result
(** [catch f] runs [f ()], converting only the session-boundary exceptions into
    [Error] while letting unexpected exceptions propagate. *)

val describe : t -> string
(** One-line human-readable description of a session failure. *)
