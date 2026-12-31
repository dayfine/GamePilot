(** Stopping whatever uses a console (docs/design/Console-Watch-Session.md, "The
    run slot, the lease and Stop"): checks the console's {!Run_slot} first
    (writing [slot.stop] and never shutting down a session's daemon), falling
    back to the legacy {!Console_claim.Claim} stop request. *)

(** How the holder ended. *)
type outcome =
  | Exited  (** the holder ended on its own *)
  | Forced  (** the holder (and any legacy per-run daemon) were killed *)

type timing = {
  grace_s : float;  (** how long the holder has to exit: 10 s *)
  kill_after_s : float;  (** SIGTERM to SIGKILL: 5 s (POSIX only) *)
  poll_s : float;
}
(** How long a stop waits at each step. *)

val timing : timing
(** The design's: 10 s, 5 s, polled every 0.2 s. *)

val end_process : ?timing:timing -> int -> unit
(** Ends a process: SIGTERM, then SIGKILL if it still runs [kill_after_s] later
    (POSIX); SIGKILL at once on Windows. *)

val find_run_key : root:string -> string -> string option
(** The console key whose active {!Run_slot} (kind [Run]) or legacy
    {!Console_claim.Claim} holds run [id]. *)

val stop :
  ?timing:timing ->
  root:string ->
  string ->
  owner:string ->
  force:bool ->
  log:(string -> unit) ->
  (outcome, string) result
(** Stops the console's active run slot (leaving any session claim and daemon
    up), or else its legacy claim holder, each step logged. A {!Run_slot.Hand}
    slot is never force-killed (its PID is the hub); returns [Error] if free,
    unreadable, or a hand holder does not release within [grace_s]. *)
