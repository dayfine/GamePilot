(** One button tap or stick tilt on a daemon, for the hub's manual control
    (docs/design/Hub-Manual-Control.md, "Input route and wire messages"): one
    connection, as [gamepilot ctl press] makes, that takes the input lease as
    the given owner, submits one press (a button, or a stick tilted) and waits
    for its [batch_done], then closes, which ends the lease. The boundary's
    exceptions (a refused lease, a daemon gone) come back as [Error] text. *)

type tap = {
  hold_ms : int;  (** how long the button is held *)
  cooldown_ms : int;  (** released for this long before the batch is done *)
}
(** How a key press becomes a press on the console. *)

(** Which stick: the left one walks, the right one turns the camera in most 3D
    games. *)
type side = Left  (** the left stick *) | Right  (** the right stick *)

val side_of_string : string -> side option
(** ["left"] or ["right"]. *)

val string_of_side : side -> string
(** ["left"] or ["right"]. *)

val default_tap : tap
(** 100 ms held, 50 ms released: long enough for every game's input read. *)

val tap :
  port:int ->
  owner:string ->
  tap ->
  Wire.button ->
  (Wire.batch_done, string) result
(** Presses the button on the daemon at [127.0.0.1:port] under the input lease
    as [owner]; [Ok] with the batch's [batch_done] once the daemon has pressed
    and released it, else why not: the lease's holder, the daemon's error (a
    button the backend lacks), or no daemon. *)

val tilt :
  port:int ->
  owner:string ->
  side ->
  Wire.stick ->
  hold_ms:int ->
  (Wire.batch_done, string) result
(** Tilts one stick on the daemon at [127.0.0.1:port] for [hold_ms], no button
    and no cooldown, so the next tilt follows at once and a held key or stick
    walks without a stop; otherwise as {!tap}. *)
