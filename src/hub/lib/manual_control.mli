(** Driving a console by hand from the hub (docs/design/Hub-Manual-Control.md):
    which consoles a person drives now, through which session's daemon, and when
    each was last tapped. The console's claim is the truth: a console is driven
    while the session named here holds its claim with a daemon up. The hub
    starts a session on a Free console (once more if it ends before its daemon
    is up); when the person leaves or stops tapping, it is kept while its watch
    page is open, then stopped. A session someone else started is driven and
    left running. A console a run holds is refused. *)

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
  session_running : string -> bool;
      (** whether the session last started on the console still runs *)
  start_error : string -> string;
      (** why the session last started on the console ended, from its output *)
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
  watch_ms : int;
      (** a left session no watch page renews this long is stopped *)
}
(** Manual control's timeouts. *)

val default_timing : timing
(** Left after 5 minutes without a tap; 20 s for a session to start; 30 s. *)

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
  | Watch  (** its watch page is open: keeps a left session of the hub's up *)

val action_of_path : string -> (string * action) option
(** The console ID and action of [/api/consoles/<id>/manual/start], [.../press],
    [.../stick], [.../stop] or [.../watch]; [None] for any other path. *)

val handle :
  t -> string -> action -> body:string -> (Yojson.Safe.t, int * string) result
(** Does the action: answers the console's state ({!status_json}'s), or the
    input with [batch_id], [seq] and [t_ms] once pressed. A tilt's body is
    [{"stick": "left"|"right", "x", "y", "hold_ms"}] (x, y in -1..1, +y up;
    20..1000 ms). [Error]: 400 bad input, 409 refused, 503 while starting. *)

val sweep : t -> unit
(** Leaves each console idle past [idle_ms], stops the hub's left session no
    watch page renewed for [watch_ms], and forgets one whose session is gone,
    never came up, or failed [idle_ms] ago. *)

val status_json : t option -> Manual_access.caller -> Yojson.Safe.t
(** [GET /api/manual]: [access] (["off"], ["local"], ["lan"]), [allowed], and
    per console [console], [state] (["starting"], ["driving"], ["watching"],
    ["leaving"], ["failed"]), [session], [ours], [watch_port], [last_press_ms]
    and [error] (why it failed), each null when unknown. *)
