(** Starting a command that outlives its terminal
    (docs/design/Console-Control.md, "The hub": runs and sessions are no one's
    children), as [gamepilot run --detach] and the hub do. POSIX: a fork in a
    new session ([setsid]), its stdin from the null device and its output to
    [log]. Windows, where [Unix.create_process] cannot detach a child from its
    console: [powershell Start-Process -WindowStyle Hidden], which can. *)

val run_id_env : string
(** ["GAMEPILOT_RUN_ID"]: the run ID the detached command takes its claim under,
    chosen by the one that started it (Console_hold.run_id). *)

val stamped : string -> string
(** An ID from a label and the local time, ["<label>-YYYYMMDD-HHMMSS"]. *)

val spawn :
  exe:string -> args:string list -> log:string -> (unit, string) result
(** Starts [exe args] detached, its output appended to [log]; [Error] when it
    could not be started (its own failures go to [log]). *)

val powershell_args :
  exe:string -> args:string list -> log:string -> string list
(** Windows: the [powershell] arguments {!spawn} runs, each argument quoted for
    PowerShell. Exposed for its test. *)
