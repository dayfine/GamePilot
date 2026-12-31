(** Named console configurations stored in [consoles.json] under the per-user
    GamePilot config directory (design:
    [docs/design/Release-and-Onboarding.md]).

    Maps a short console id (such as ["console-a"] or ["mgba"]) to its backend
    and device parameters so [gamepilot run ... --console <id>],
    [gamepilot setup], [gamepilot doctor], and the local UI share one source of
    truth without repeating [--backend], [--serial], or [--capture] flags. *)

(** How GamePilot drives a console. *)
type backend =
  | Switch of {
      serial : string option;
          (** Controller serial port (e.g. ["/dev/cu.usbserial-..."] or
              ["COM3"]); [None] for capture-only / dry-run setups. *)
      capture : string;
          (** The daemon's [--capture]: an index (["0"]), a card's AVFoundation
              id on macOS (["avf:0x110000534d2109"], stable across launches,
              unlike an index) or a device path. *)
      capture_fourcc : string option;
          (** Optional 4-character ASCII pixel format code passed as
              [--capture-fourcc] (e.g. ["YUYV"], ["MJPG"]); [None] keeps the
              daemon's default. *)
    }
      (** A Nintendo Switch driven through a controller board and capture card.
      *)
  | Mgba of { port : int  (** mGBA bridge TCP port (default 47810). *) }
      (** A local mGBA emulator instance connected over its Lua bridge. *)

type console = {
  id : string;
      (** Short identifier for [--console ID] (lowercase, digits, [-], [_]). *)
  name : string;  (** Display label (e.g. ["Console A"]). *)
  backend : backend;  (** Backend and device settings for this console. *)
  watch_port : int option;
      (** Optional default watch page port for this console ([1..65535]). *)
}
(** One configured console entry in [consoles.json]. *)

type t = console list
(** All configured consoles in display order. *)

val default_mgba_port : int
(** Default mGBA bridge port (47810). *)

val console_id_env : string
(** Environment variable naming the default console (["GAMEPILOT_CONSOLE_ID"]).
*)

val default_path : unit -> string
(** Default path to [consoles.json]:
    [Repo_io.Repo_files.data_dir "GAMEPILOT_CONFIG" "config" / "consoles.json"].
*)

val valid_id : string -> bool
(** Whether [id] is non-empty and uses only lowercase ASCII letters, digits,
    ['-'], or ['_']. *)

val valid_capture_fourcc : string -> bool
(** Whether [s] is a 4-character printable ASCII FourCC code (not starting with
    a space, e.g. ["YUYV"], ["MJPG"]). *)

val of_json : Yojson.Safe.t -> (t, string) result
(** Decodes a [consoles.json] object ([{"consoles": [...]}]). *)

val to_json : t -> Yojson.Safe.t
(** Encodes [t] as a [consoles.json] object. *)

val load : ?path:string -> unit -> (t, string) result
(** Reads [consoles.json] from [path] (default {!default_path}); returns [Ok []]
    when the file does not exist. *)

val save : ?path:string -> t -> (unit, string) result
(** Writes [consoles.json] to [path] (default {!default_path}), creating parent
    directories as needed. *)

val find : t -> string -> console option
(** Finds a console by its [id]. *)

val upsert : t -> console -> t
(** Replaces the console with the same [id], or appends it if new. *)

val remove : t -> string -> t * bool
(** Removes the console with [id]; returns the updated list and whether an entry
    was removed. *)

val to_run_args : console -> string list
(** CLI flags corresponding to [console] ([--backend], [--capture],
    [--capture-fourcc], [--serial], or [--mgba-port]). *)

val match_by_flags : t -> string list -> console option
(** Finds a configured console matching [--serial] and [--capture] (or
    [--mgba-port]) in a [gamepilot run] flag list. *)

val lookup : t -> string -> (console, string) result
(** The console a person named: ["console-b"], ["B"], ["b"] or ["console b"]
    (Console_name's forms); an error lists the ids to choose from. *)

val resolve :
  ?path:string ->
  ?env_console_id:string option ->
  string option ->
  (console, string) result
(** {!lookup} of an explicit name, else [GAMEPILOT_CONSOLE_ID] ([env_console_id]
    in tests), else the only configured console; else an error listing them. *)

val effective_watch_port : explicit:int option -> console -> int
(** Watch port to bind: [explicit] when given, else [console.watch_port], else
    [0] (any free port). *)

val expand_console_flag :
  ?path:string ->
  ?env_console_id:string option ->
  string list ->
  (string list, string) result
(** Prepends {!to_run_args} of the console [--console] names ({!lookup}), or of
    the only configured one when no flag or [GAMEPILOT_CONSOLE_ID] picks a
    backend; adds its [--watch-port] to a watched run that has none. *)

val describe : console -> string
(** One-line human-readable summary of [console]. *)

module Device_discovery : sig
  type capture_device = {
    index : string;  (** OpenCV / daemon [--capture] index (e.g. ["0"]). *)
    device_id : string;  (** Platform unique device id, or [""] if unknown. *)
    name : string;  (** Human-readable device name (e.g. ["USB Video"]). *)
  }
  (** One discovered video capture device. *)

  val is_serial_device_name : string -> bool
  (** Whether a [/dev] entry name looks like a USB Switch controller serial
      port. *)

  val parse_capture_lines : string list -> capture_device list
  (** Pure parser for tab-separated [INDEX\tID\tNAME] lines. *)

  val discover_serial_ports : unit -> string list
  (** Scans [/dev] on Unix for connected USB serial ports (sorted). *)

  val discover_capture_devices : unit -> capture_device list
  (** Enumerates available capture devices on the host. *)

  val suggest_consoles :
    serials:string list ->
    captures:capture_device list ->
    (string * string * string option * string) list
  (** Pairs discovered serial ports and capture devices into
      [(id, name, serial, capture)] tuples ([console-a] / ["Console A"], ...);
      [capture] is ["avf:" ^ device_id] for a macOS id, the device path on
      Linux, else the index. *)
end
