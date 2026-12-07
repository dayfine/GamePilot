(** A run on a console whose session is idle
    (docs/design/Console-Watch-Session.md, phase 1, a stopgap until runs attach
    to the session): the run stops the session, takes the console, and starts a
    session again on the same ports once it has let the console go, pass or
    fail. Idle: a session the hub did not start for a person (its ID does not
    start with {!hub_session_prefix}) whose daemon is up and holds no input
    lease. *)

type session = {
  console : string;  (** its claim key: a configured console's ID *)
  port : int;  (** its daemon's RPC port *)
  watch_port : int option;  (** its watch page's *)
  args : string list;  (** the flags it was started with (its claim's) *)
}
(** A session a run stopped: what it starts again with. *)

type steps = {
  lease_free : port:int -> bool;
      (** whether the daemon on [port] answers and holds no input lease *)
  stop : string -> (unit, string) result;
      (** stops the console's holder and waits until it let go *)
  start : session -> (unit, string) result;
      (** starts a session, detached; [Error] when it has no daemon soon *)
}
(** What a handover reads and does on the console. *)

val hub_session_prefix : string
(** ["hub-manual-"]: the ID of a session the hub started for a person. *)

val idle : steps -> Console_claim.Claim.view -> session option
(** The holder as a session a run may stop, when it is an idle one. *)

val restart_flags : session -> string list
(** The session's [console watch] flags: the ones it was started with, then
    [--port] and [--watch-port] for the ports it had (the last of a flag wins),
    so a session started on port 0 comes back on the same port. *)

val take :
  steps ->
  ?args:string list ->
  root:string ->
  string ->
  kind:Console_claim.Claim_record.kind ->
  id:string ->
  owner:string ->
  (Console_claim.Claim.held * session option, string) result
(** {!Console_claim.Claim.take}, and for a run whose console an idle session
    holds, the session stopped first: the claim, and the session to start again
    after it is released ({!give_back}). A session stopped for a take that then
    fails is started again at once. [args]: as {!Console_claim.Claim.take}'s. *)

val give_back : steps -> session option -> unit
(** Starts the stopped session again, if any, saying so. *)

val console_steps : root:string -> steps
(** The real ones: the daemon's [status], {!Console_stop.stop} as this run's
    owner, and {!Session_start.detached} of this executable, waiting until the
    session's claim names a daemon ([Error] with the session's output file when
    none does within 15 s). *)
