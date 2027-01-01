(** Free-space floor for the runs folder: warns below {!warn_gib} and refuses
    new runs below {!refuse_gib}, pointing at [gamepilot runs gc --apply]. On
    Unix, free space is read with [df -kP]; on Windows it reports {!Unknown} so
    runs are never falsely blocked. *)

val warn_gib : float
(** Free space below this threshold (50 GiB) produces {!Low}. *)

val refuse_gib : float
(** Free space below this threshold (10 GiB) produces {!Full}. *)

val off_env : string
(** ["GAMEPILOT_DISK_FLOOR"]: when set to ["off"], {!check} and {!poll_monitor}
    pass without querying the disk. *)

val check_interval_s : float
(** Default interval (60 s) between periodic disk-floor checks in a console
    session. *)

val is_disabled : ?getenv:(string -> string option) -> unit -> bool
(** True when {!off_env} is set to ["off"]. *)

(** Free-space verdict for a directory's filesystem. *)
type status =
  | Ok of { free_gib : float }  (** At or above the warning floor. *)
  | Low of { free_gib : float; warn_gib : float }
      (** Below [warn_gib] but at or above [refuse_gib]. *)
  | Full of { free_gib : float; refuse_gib : float }
      (** Below [refuse_gib]: new runs are refused. *)
  | Unknown of string  (** Free space could not be determined, with reason. *)

val judge : ?warn_gib:float -> ?refuse_gib:float -> int64 -> status
(** Classifies [free_bytes] against [warn_gib] (default {!warn_gib}) and
    [refuse_gib] (default {!refuse_gib}). *)

val message : status -> string
(** Human-readable line describing [status]; {!Low} and {!Full} name
    [gamepilot runs gc --apply]. *)

val parse_df_k_output : string -> (int64, string) result
(** Parses POSIX [df -kP] stdout into available bytes (1024-byte blocks times
    1024), handling wrapped device lines and mount points containing spaces. *)

val free_bytes : string -> (int64, string) result
(** Available bytes on the filesystem of [dir] (or its nearest existing
    ancestor). Returns [Error] on Windows or if [df -kP] fails. *)

val status_of :
  ?free_bytes:(string -> (int64, string) result) ->
  ?warn_gib:float ->
  ?refuse_gib:float ->
  string ->
  status
(** Queries [free_bytes] (default {!free_bytes}) for [dir] and classifies it
    with {!judge}; a probe error becomes {!Unknown}. *)

val check :
  ?free_bytes:(string -> (int64, string) result) ->
  ?warn_gib:float ->
  ?refuse_gib:float ->
  ?getenv:(string -> string option) ->
  runs_dir:string ->
  log:(string -> unit) ->
  unit ->
  (unit, string) result
(** Pre-run floor gate for [runs_dir]: silent on {!Ok} or when {!off_env} is
    ["off"], logs via [log] and passes on {!Low} or {!Unknown}, and returns
    [Error] on {!Full}. *)

type monitor
(** Periodic disk-floor monitor that probes at most once per interval and emits
    a log line only on transitions into {!Low}/{!Full} or recovery to {!Ok}. *)

val create_monitor :
  ?interval_s:float ->
  ?free_bytes:(string -> (int64, string) result) ->
  ?warn_gib:float ->
  ?refuse_gib:float ->
  ?getenv:(string -> string option) ->
  runs_dir:string ->
  unit ->
  monitor
(** Creates a periodic monitor for [runs_dir] with interval [interval_s]
    (default {!check_interval_s}). *)

val poll_monitor : now_s:float -> monitor -> string option
(** Advances [monitor] at timestamp [now_s] (seconds): probes only when due and
    returns a log line when entering {!Low}, entering {!Full}, or recovering to
    {!Ok}. *)
