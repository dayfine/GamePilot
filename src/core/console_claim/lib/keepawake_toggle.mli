(** The keep-awake toggle (docs/design/Console-Control.md, "Keep-awake"): the
    setting a person put in force by hand, from the hub, the watch page or
    [gamepilot console keepawake], kept as [keepawake] in the console's
    [console.json] so it outlives one daemon (a run starts one per checkpoint)
    and works with no page. It holds until the next run takes the console, which
    applies its own default again; each change is a line in the console's
    history. *)

type setting = {
  on : bool;
  seconds : int;  (** how long the console idles before a press *)
  key : string;  (** a button's name, or ["RStickNudge"] *)
}
(** Keep-awake on or off; off keeps the seconds and key for the next on. *)

type toggled = { setting : setting; by : string; at_ms : int }
(** The setting in force, who toggled it and when (Unix ms). *)

val default_seconds : int
(** 180: the daemon's own idle time on the Switch. *)

val default_key : string
(** ["RStickNudge"]: what a console with no game yet gets (the design's decision
    17), harmless where a button is not (B backs out of PLZA's new-game menus).
*)

val max_seconds : int
(** 86400: the longest idle time the daemon takes. *)

val read : root:string -> string -> (toggled option, string) result
(** The console's toggle, if one is in force. [Error] when [console.json] cannot
    be read. *)

val turned : on:bool -> ?seconds:int -> ?key:string -> toggled option -> setting
(** The setting a toggle to [on] makes: the seconds and key given, else the last
    toggle's, else {!default_seconds} and {!default_key}. *)

val set :
  root:string -> string -> owner:string -> setting -> (unit, string) result
(** Puts [setting] in force as [owner], keeping [console.json]'s other fields;
    [Error] for seconds outside 1..{!max_seconds}. *)

val clear : root:string -> string -> (unit, string) result
(** The next run took the console: no toggle is in force any more. *)

val describe : setting -> string
(** ["on: RStickNudge after 180 s idle"] or ["off"]. *)
