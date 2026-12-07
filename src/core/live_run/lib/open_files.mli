(** Which processes have a file or port open, from [lsof -F pcn], which reads
    the kernel's open-file table and never opens anything itself: the hub's
    check that no app outside GamePilot holds a console's serial port
    (Console_occupant), the process on a port a daemon could not bind, and the
    name of a daemon a dead holder left behind. *)

type t = {
  pid : int;
  command : string;  (** the process's name, as [lsof +c 0] gives it *)
  name : string;  (** the open file: a device path, or [host:port] *)
}
(** A process with a file open. *)

val parse : string list -> t list
(** The entries in [lsof -F pcn] output lines: a [p<pid>] line, then a
    [c<command>] line, then one [n<name>] line per open file (other field lines
    are skipped). *)

val list : string list -> t list
(** Runs [lsof -F pcn +c 0] with the given selection arguments; [] on Windows or
    when lsof cannot run. *)

val on_port : int -> t option
(** The process listening on TCP [port] on this machine. *)

val command_of : int -> string option
(** Process [pid]'s name. *)
