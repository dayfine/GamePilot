(** Driving a console by hand from the hub (docs/design/Hub-Manual-Control.md):
    which consoles a person drives now, through which session's daemon, and when
    each was last tapped. The console's claim is the truth: a console is driven
    while the session named here holds its claim with a daemon up. The hub
    starts a session on a Free console and stops it when the person leaves or
    stops tapping; a session someone else started is driven and left running. A
    console a run holds is refused. *)

module Claim = Console_claim.Claim

type console_steps = {
  read_claim : string -> Claim.state;  (** a console's claim, by console ID *)
  list_claims : unit -> (string * Claim.state) list;
      (** every console's claim that is not Free, by console ID *)
  admit : string -> (unit, string) result;
      (** whether the hub's owner may use the console now (Off, reserved) *)
  start_session : string -> (string, string) result;
      (** starts a session on the console, detached; its session ID, which
          starts with {!hub_session_prefix} *)
  stop_session : string -> unit;
      (** asks whatever holds the console to stop (gamepilot stop) *)
  tap : port:int -> Wire.button -> (Wire.batch_done, string) result;
      (** one tap on the daemon at that RPC port ({!Daemon_tap.tap}) *)
  tilt :
    port:int ->
    Daemon_tap.side ->
    Wire.stick ->
    hold_ms:int ->
    (Wire.batch_done, string) result;
      (** one stick tilted for [hold_ms] on the daemon at that RPC port
          ({!Daemon_tap.tilt}) *)
  release : port:int -> unit;
      (** the person left the daemon at that RPC port: its input lease is given
          back ({!Daemon_tap.close}) *)
  now_ms : unit -> int;  (** Unix time in ms *)
}
(** What manual control reads and does on the consoles. *)

type t
(** The consoles being driven, and the access manual control was turned on with.
*)

type timing = {
  idle_ms : int;  (** a console with no tap this long is left *)
  start_ms : int;  (** a session the hub started gets this long to come up *)
}
(** Manual control's timeouts. *)

val default_timing : timing
(** Left after 5 minutes without a tap; 20 s for a session to start. *)

val hub_session_prefix : string
(** ["hub-manual-"]: the start of the session ID of every session the hub starts
    for manual control. *)

val create : ?timing:timing -> Manual_access.access -> console_steps -> t
(** Manual control with nothing driven yet, except the sessions an earlier hub
    started (their IDs start with {!hub_session_prefix}), which this one times
    out from now. *)

val access : t -> Manual_access.access
(** Where manual control is accepted from. *)

(** What a request asks of a console. *)
type action =
  | Start  (** take it: drive its session, or start one *)
  | Press  (** one tap, the body naming the button *)
  | Stick  (** one stick tilt, the body naming the stick, tilt and hold *)
  | Leave  (** stop driving it *)

val action_of_path : string -> (string * action) option
(** The console ID and action of [/api/consoles/<id>/manual/start], [.../press],
    [.../stick] or [.../stop]; [None] for any other path. *)

val handle :
  t -> string -> action -> body:string -> (Yojson.Safe.t, int * string) result
(** Does the action on the console: its state as {!status_json} gives one
    console, or for a tap [console], [button], [batch_id], [seq] and [t_ms] once
    the daemon has pressed it. A tilt's body is
    [{"stick": "left"|"right", "x": X, "y": Y, "hold_ms": N}] (x and y in -1..1,
    +x right, +y up; N in 20..1000); its answer has [console], [stick], [x],
    [y], [hold_ms], [batch_id], [seq] and [t_ms]. A tap or a tilt restarts the
    idle time. [Error (code, why)]: 400 for an unknown button or a bad tilt, 409
    when a run holds the console, Off or a reservation refuses it, its session
    cannot be started, it is not driven, or the daemon refused the input, 503
    while its session starts. *)

val sweep : t -> unit
(** Leaves each console idle past [idle_ms], and forgets one whose session is
    gone or never came up. *)

val status_json : t option -> Manual_access.caller -> Yojson.Safe.t
(** [GET /api/manual]: [access] (["off"], ["local"] or ["lan"]), [allowed]
    (whether this caller may drive), and [consoles], each with [console],
    [state] (["starting"], ["driving"], or ["leaving"]: left while its session
    was starting, stopped once it is up), [session], [ours] (the hub started
    it), [watch_port] (null until known) and [last_press_ms] (null before the
    first tap). *)
