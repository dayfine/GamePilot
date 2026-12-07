(** Button taps and stick tilts on a daemon, for the hub's manual control
    (docs/design/Hub-Manual-Control.md, "Input route and wire messages"). A
    person driving a console gets one {!link}: one connection, opened on the
    first input and kept until they leave, that takes the input lease from
    whoever holds it ([lease.acquire] with [take_over], v1.28: padbridge, a
    [gamepilot ctl] tap) and keeps it. So while the person drives, nothing
    else's input lands and keep-awake never presses (the daemon's rule while a
    lease is held); leaving closes the connection, which ends the lease and
    hands the console back. Each input is one [submit] answered at its
    [batch_done]. The boundary's exceptions (a daemon gone) come back as [Error]
    text. *)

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

type link
(** One person's connection to one daemon, holding its input lease. *)

val connect : port:int -> owner:string -> ttl_ms:int -> link
(** A link to the daemon at [127.0.0.1:port] that takes the lease as [owner] for
    [ttl_ms] without input. Nothing is sent before the first input. *)

val port : link -> int
(** The daemon's RPC port. *)

val alive : link -> bool
(** [false] once its connection failed or ended: the next input needs a new
    link. *)

val tap : link -> tap -> Wire.button -> (Wire.batch_done, string) result
(** Presses the button; [Ok] with the batch's [batch_done] once the daemon has
    pressed and released it, else why not: the daemon's error (a button the
    backend lacks), or no daemon. A lease another client took while this one had
    lapsed is taken back once. *)

val tilt :
  link -> side -> Wire.stick -> hold_ms:int -> (Wire.batch_done, string) result
(** Tilts one stick for [hold_ms], no button and no cooldown, so the next tilt
    follows at once and a held key or stick walks without a stop; otherwise as
    {!tap}. *)

val close : link -> unit
(** Ends the connection once the input in flight is answered, which ends the
    lease and releases every button; returns when it has ended. *)
