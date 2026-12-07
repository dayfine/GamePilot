(** Replay handler: runs a program against a recorded wire log
    ([protocol/v1/14-wire_log.line.json] format) instead of the daemon.

    Daemon output is fed to the program in log order, its clock the log's
    [t_ms]. Each message the program sends must match the log's next client
    message, and the program may not read output the daemon produced after a
    message the program has not sent yet: else a {!Divergence}. A log of several
    clients replays the one that sent its first client message. Pure: no
    sockets, no clock, nothing written. *)

exception Divergence of string
(** Names the log line and what the program and the log each did. *)

type log

val log_of_lines : string list -> (log, string) result
(** One JSON object per line; blank lines are skipped. The first bad line is an
    [Error] naming its line number. *)

val log_of_file : string -> (log, string) result
(** {!log_of_lines} of the file's lines. *)

val run : log -> (unit -> 'a) -> 'a
(** Runs the program against the log. Raises {!Divergence} (also when the
    program returns with client messages unsent, unless one of its waits timed
    out at a recorded point), or [Effects.Disconnected] when the program waits
    past the end of the log. *)

val run_with_backend : log -> (Wire.backend -> 'a) -> 'a
(** {!run}, the program given the [backend] of the log's recorded [hello] reply
    (where the game picture sat in the frame), as [Session.run_with_backend]
    gives it live. *)

val check_with_backend :
  log -> (Wire.backend -> ('a, string) result) -> ('a, string) result
(** Run a result-returning checkpoint and report divergence, disconnection, stop
    and daemon errors as values. *)
