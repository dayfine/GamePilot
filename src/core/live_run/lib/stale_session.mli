(** Stale watch-session detection and restart
    (docs/design/Console-Watch-Session.md, "The stale daemon rule"): compares a
    running session daemon's recorded binary mtime against the current daemon
    binary, checks the daemon's input lease, and stops the session claim when
    idle so the caller can start a fresh session. *)

(** Result of checking a running session daemon for staleness. *)
type decision =
  | Fresh  (** The session daemon is up to date or [--keep-session] was set. *)
  | Restarted  (** The stale session was stopped; start a fresh session now. *)
  | Lease_busy of string
      (** The daemon is stale, but a client currently holds its input lease. *)

type session_steps = {
  start_session : console:string -> (string, string) result;
      (** Starts a detached session for [console]; returns its log file path. *)
  wait_for_daemon : root:string -> string -> Session_start.started;
      (** Waits for [console]'s session claim to publish a daemon port. *)
  stop_session : root:string -> string -> owner:string -> (unit, string) result;
      (** Stops a stale session claim and waits for it to free. *)
  daemon_mtime : unit -> float option;
      (** Modification time of the current daemon binary, for staleness checks.
      *)
  lease_holder : port:int -> string option;
      (** Active input lease holder on [port], or [None] when free. *)
}
(** How {!Console_hold.with_target} starts, checks, stops and awaits a console's
    persistent watch session. *)

val session_steps_for : ?daemon:string -> unit -> session_steps
(** Real session steps using [daemon] (or the default daemon binary) for
    staleness checks and fresh session startup. *)

val file_mtime : string -> float option
(** Modification time of [path] in seconds since epoch, or [None] on error. *)

val is_stale : current_mtime:float option -> recorded_mtime:float option -> bool
(** [true] when [current_mtime] is newer than [recorded_mtime]; [false] when
    either is [None]. *)

val lease_holder : port:int -> string option
(** Describes the active input lease holder reported by [status] on [port], or
    [None] when the lease is free or the daemon does not answer. *)

val stop_session :
  ?timing:Console_stop.timing ->
  root:string ->
  string ->
  owner:string ->
  (unit, string) result
(** Stops a console's persistent session claim directly (leaving any active
    {!Run_slot} untouched), waiting up to [timing.grace_s] before forcing it. *)

val stop_if_stale :
  root:string ->
  key:string ->
  owner:string ->
  keep_session:bool ->
  current_mtime:float option ->
  lease_holder:(port:int -> string option) ->
  stop_session:(root:string -> string -> owner:string -> (unit, string) result) ->
  Console_claim.Claim_record.daemon ->
  (decision, string) result
(** Checks whether [daemon] is older than [current_mtime]; when stale and no
    input lease is held (and [not keep_session]), stops the session claim. *)

val ensure_daemon :
  root:string ->
  steps:session_steps ->
  keep_session:bool ->
  owner:string ->
  string ->
  (Console_claim.Claim_record.daemon, string) result
(** Ensures console [key] has a fresh running watch-session daemon: restarts a
    stale session when idle (unless [keep_session]), starts a detached session
    when free, or returns an error naming who holds the claim or lease. *)
