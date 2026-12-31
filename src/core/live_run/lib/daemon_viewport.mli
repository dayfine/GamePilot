(** Tells a console's running daemon where the game picture sits in the frame
    (docs/design/Console-Watch-Session.md, "How a run attaches"): the
    [viewport.set] method (protocol/v1, v1.29), on a connection of its own, so a
    run pushes its viewport before connecting and restores it when done. *)

val request_line : string -> string
(** The [viewport.set] request for a [--viewport] value, one line with its
    newline. *)

val setting_of_reply : string -> (Wire.Viewport_setting.t, string) result
(** The daemon's reply line: the viewport in force, or why not (the daemon's
    error, such as an invalid value, or a reply that is not one). *)

val reply_timeout_s : float
(** How long {!set} waits for the reply: a daemon stuck on its board answers
    nothing, and the caller must not hang on it. *)

val set : port:int -> string -> (Wire.Viewport_setting.t, string) result
(** Sends the viewport value to the daemon at [127.0.0.1:port] and returns the
    setting it says is in force; [Error] when no daemon answers there in
    {!reply_timeout_s} or it refuses. *)
