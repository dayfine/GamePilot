(** Starting a console's session detached (docs/design/Console-Watch-Session.md,
    phase 1): [gamepilot console watch --console ID --foreground], no one's
    child, so it outlives the command that started it. [console watch] starts
    one this way, and so does a run that stopped the console's idle session
    ({!Session_handover}). *)

val foreground_flag : string
(** ["--foreground"]: [console watch] holds the console itself, as the session
    process, instead of starting one. *)

val id_label : string
(** ["manual"]: a session's ID is its label and the local time. *)

val argv : console:string -> string list -> string list
(** The session process's arguments: [console watch], the given flags, then
    [--console] and {!foreground_flag}. *)

val own_flags : string list -> string list
(** A session's own flags from its [console watch] arguments: all but
    [--console] and {!foreground_flag}, which {!argv} adds. The session records
    them in its claim so it starts again the same way
    ({!Session_handover.restart_flags}). *)

val detached :
  exe:string ->
  runs_dir:string ->
  console:string ->
  string list ->
  (string * string, string) result
(** Starts [exe] with {!argv} detached, under a new session ID; the ID and the
    file its output goes to ([<runs_dir>/.detached/<ID>.out]). *)

(** How a session's start ended. *)
type started =
  | Up of Console_claim.Claim_record.holder  (** its claim names a daemon *)
  | Taken of Console_claim.Claim_record.holder
      (** a run took the console first *)
  | Timed_out  (** no daemon by then *)

val wait_for_daemon : root:string -> string -> timeout_s:float -> started
(** The console's session once its claim names a daemon, polled until
    [timeout_s]. *)
