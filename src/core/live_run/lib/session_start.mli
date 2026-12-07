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

val detached :
  exe:string ->
  runs_dir:string ->
  console:string ->
  string list ->
  (string * string, string) result
(** Starts [exe] with {!argv} detached, under a new session ID; the ID and the
    file its output goes to ([<runs_dir>/.detached/<ID>.out]). *)

val wait_for_daemon :
  root:string ->
  string ->
  timeout_s:float ->
  Console_claim.Claim_record.holder option
(** The console's session once its claim names a daemon, polled until
    [timeout_s]; [None] when none did by then, or another kind of holder took
    the console. *)
