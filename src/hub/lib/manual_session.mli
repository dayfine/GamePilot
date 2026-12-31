(** The hub's side of manual control on real consoles
    (docs/design/Console-Watch-Session.md, "One page"): claims and
    {!Live_run.Run_slot}s (kind [Hand]) under the hub's runs folder, a
    persistent [gamepilot console watch --console ID] session started when Free,
    and each tap through one {!Daemon_tap.link} per driven daemon as the hub's
    owner until the person leaves. *)

val owner : unit -> string
(** ["hub-manual:"] and the OS user ({!Console_claim.Owner.current}): the input
    lease's owner in the daemon's wire log. *)

val session_argv :
  console:string ->
  runs_dir:string ->
  config_path:string ->
  listen:string option ->
  string list
(** The [gamepilot] arguments of a session on the console: [console watch] with
    the hub's runs folder and [consoles.json], its RPC port any free one (the
    claim names it), in the foreground (the hub follows its PID), and [--listen]
    when the hub listens beyond 127.0.0.1. *)

val start_error_of_output : string -> string
(** Why a session's output says it ended before its daemon was up: the daemon's
    last own line (["daemon: cannot bind ..."]), else the last line that is not
    the board's or the session's own, ignoring the usage text after it. *)

val hub_console_steps : Run_manager.t -> Manual_control.console_steps
(** {!Manual_control.console_steps} on the consoles in the hub's
    [consoles.json]. *)
