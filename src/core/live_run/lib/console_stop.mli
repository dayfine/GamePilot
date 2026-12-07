(** Stopping whatever holds a console (docs/design/Console-Control.md,
    "Stopping"), as [gamepilot stop] and the hub do: the claim's stop request,
    the daemon's Stop so the buttons are released at once, and force when the
    holder has not exited [grace_s] later (or at once with [force]). *)

(** How the holder ended. *)
type outcome =
  | Exited  (** the holder ended on its own *)
  | Forced  (** the holder (and its daemon) were killed *)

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

val stop :
  ?timing:timing ->
  root:string ->
  string ->
  owner:string ->
  force:bool ->
  log:(string -> unit) ->
  (outcome, string) result
(** Stops the console's holder, as [owner], each step logged. [Error] when the
    console is free or its claim cannot be read. *)
