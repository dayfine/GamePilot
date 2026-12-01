(** Tells a console's running daemon which keep-awake is in force
    (docs/design/Console-Control.md, "Keep-awake"): the [keepawake.set] method
    (protocol/v1, v1.26), on a connection of its own, so it reaches the daemon
    while a program holds the input lease and never counts as the program's in
    replay. The daemon knows the setting, never why. *)

val request_line : Wire.Keepawake.setting -> string
(** The [keepawake.set] request, one line with its newline. *)

val setting_of_reply : string -> (Wire.Keepawake.setting, string) result
(** The daemon's reply line: the setting now in force, or why not (the daemon's
    error, such as a key it does not take, or a reply that is not one). *)

val reply_timeout_s : float
(** How long {!set} waits for the reply: a daemon stuck on its board answers
    nothing, and the caller (the CLI, the hub) must not hang on it. *)

val set :
  port:int -> Wire.Keepawake.setting -> (Wire.Keepawake.setting, string) result
(** Sends the setting to the daemon at [127.0.0.1:port] and returns the one it
    says is in force; [Error] when no daemon answers there in {!reply_timeout_s}
    or it refuses. *)
