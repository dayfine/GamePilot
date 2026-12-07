(** Who holds a console's controller board when it is not GamePilot: an app
    outside GamePilot (the Pokémon Automation C++ app, SerialPrograms) with the
    console's serial port open. The hub shows it on the console's card and
    refuses Take Control and launches there, since GamePilot sees no claim.

    The facts come from [lsof -F pcn] on the configured serial ports, which
    reads the kernel's open-file table and never opens a port itself. A
    console's capture card cannot be seen this way (macOS serves cameras through
    CoreMediaIO, not a device file), so the serial port is the evidence. *)

type holder = {
  pid : int;
  command : string;  (** the process's name, as [lsof +c 0] gives it *)
  device : string;  (** the open file, e.g. [/dev/cu.usbmodem5C94...] *)
}
(** A process holding a device open. *)

val parse_lsof : string list -> holder list
(** The holders in [lsof -F pcn] output lines: a [p<pid>] line, then a
    [c<command>] line, then one [n<name>] line per open file (other field lines
    are skipped). *)

type t = {
  pid : int;
  command : string;
  app : string;
      (** what to call it: ["Pokémon Automation"] for SerialPrograms *)
}
(** A process outside GamePilot holding a console's serial port. *)

val is_gamepilot : string -> bool
(** Whether a process name is GamePilot's own ([gamepilot], [gamepilot_daemon],
    with or without [.exe]). *)

val app_name : string -> string
(** A known app's name for its process name, else the process name. *)

val outside : holder list -> Console_config.console -> t option
(** The first process that is not GamePilot's and holds the console's serial
    port; [None] for a console with no serial port (mGBA, capture only). *)

val describe : t -> string
(** ["Pokémon Automation (SerialPrograms, pid 80238)"]. *)

val to_json : t -> Yojson.Safe.t
(** [pid], [command], [app] and [text] ({!describe}). *)

val probe : Console_config.console list -> holder list
(** Runs [lsof] on the consoles' serial ports that exist; [] on Windows, when
    there are none, or when lsof cannot run. *)

val check_free : Console_config.console -> (unit, string) result
(** [Error] naming the app when one outside GamePilot holds the console
    ({!probe} on its serial port): GamePilot must not drive it then. *)

val on_port : holder list -> Console_config.console -> holder option
(** The first process, GamePilot's included, that holds the console's serial
    port; [None] for a console with no serial port. *)

val check_unheld : Console_config.console -> (unit, string) result
(** [Error] naming the process when any process holds the console's serial port
    ({!probe}): checked before starting a daemon on a console its claim says is
    Free, so a daemon whose claim lives in another runs folder is not doubled.
*)
