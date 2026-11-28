(** Local control records shared by the CLI and UI. A stop request is addressed
    to a unique run directory, so stale records cannot signal a reused PID. *)

type entry = {
  id : string;
  runner_pid : int;
  program : string;
  serial : string option;
  mgba_port : string option;
  daemon_pid : int option;
  watch_url : string option;
  log_dir : string option;
  status : string;
}
(** Metadata for a live run. Daemon fields track the current checkpoint. *)

val new_id : unit -> string
(** Creates a run ID independent of any process ID. *)

val log_path : runs_dir:string -> string -> string
(** Location of the detached runner’s combined stdout and stderr. *)

val register :
  runs_dir:string ->
  id:string ->
  program:string ->
  serial:string option ->
  mgba_port:string option ->
  (unit, string) result
(** Publishes runner metadata before starting the program. *)

val finish : unit -> unit
(** Marks this process’s run ended. *)

val requested : unit -> bool
(** Whether the current run has received a stop request. *)

val request_current : unit -> unit
(** Requests a stop in this process. Safe to call from a signal handler. *)

val publish_daemon :
  pid:int -> watch_url:string option -> log_dir:string -> unit
(** Publishes the owned checkpoint daemon and its log directory. *)

val clear_daemon : pid:int -> unit
(** Clears the live page for the checkpoint daemon that just exited. *)

val list : runs_dir:string -> entry list
(** Returns registered runs that are still active. *)

val request : runs_dir:string -> string -> (unit, string) result
(** Requests that an active run stop. *)

val registered : runs_dir:string -> string -> bool
(** Whether the run published its startup metadata. *)

val request_pending : runs_dir:string -> string -> (unit, string) result
(** Requests a stop for a UI child whose ID is already reserved. *)

val with_serial :
  string option -> (unit -> ('a, string) result) -> ('a, string) result
(** Holds an exclusive lease on a controller’s serial port for the operation. *)

val stop_path : unit -> string option
(** The current run’s stop marker, passed to its owned watch daemon. *)

val keepawake_path : unit -> string option
(** Workspace for a run’s keep-awake choice across checkpoint daemon restarts.
*)
