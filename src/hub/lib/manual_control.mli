(** Driving a console by hand from the hub
    (docs/design/Console-Watch-Session.md, "One page";
    docs/design/Hub-Manual-Control.md): takes the console's {!Live_run.Run_slot}
    (kind [Hand]) on its persistent watch session, starting a persistent session
    when the console is Free. Leaving, an idle timeout, or a slot stop request
    releases the daemon input lease and the run slot while leaving the
    persistent watch session running. *)

module Claim = Console_claim.Claim

type console_steps = {
  read_claim : string -> Claim.state;  (** a console's claim, by console ID *)
  admit : string -> (unit, string) result;
      (** whether the hub's owner may use the console (Off, reserved) *)
  acquire_slot : string -> (unit, string) result;
      (** takes the console's run slot as [Hand]; [Error] names the holder *)
  release_slot : string -> unit;
      (** releases the console's hand run slot if this hub holds it *)
  slot_stop_requested : string -> bool;
      (** whether [slot.stop] is set for the console's active hand slot *)
  start_session : string -> (string, string) result;
      (** starts the console's persistent watch session detached; its ID *)
  session_running : string -> bool;
      (** whether the session last started on the console still runs *)
  start_error : string -> string;
      (** why the session last started on the console ended, from its output *)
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
      (** gives back the input lease on the daemon at that RPC port
          ({!Daemon_tap.close}) *)
  now_ms : unit -> int;  (** Unix time in ms *)
}
(** What manual control reads and does on the consoles. *)

type t
(** The consoles being driven, and the access manual control was turned on with.
*)

type timing = {
  idle_ms : int;  (** a console with no tap this long is left *)
  start_ms : int;  (** a started session gets this long to come up *)
}
(** Manual control's timeouts. *)

val default_timing : timing
(** Left after 5 minutes without a tap; 20 s for a session to start. *)

val create : ?timing:timing -> Manual_access.access -> console_steps -> t
(** Manual control with nothing driven yet. *)

val access : t -> Manual_access.access
(** Where manual control is accepted from. *)

(** What a request asks of a console. *)
type action =
  | Start
      (** take it: hold its hand slot and drive its session, or start one *)
  | Press  (** one tap, the body naming the button *)
  | Stick  (** one stick tilt, the body naming the stick, tilt and hold *)
  | Leave  (** stop driving it, leaving its watch session running *)

val action_of_path : string -> (string * action) option
(** The console ID and action of [/api/consoles/<id>/manual/start], [.../press],
    [.../stick] or [.../stop]; [None] for any other path. *)

val handle :
  t -> string -> action -> body:string -> (Yojson.Safe.t, int * string) result
(** Does the action: answers the console's state ({!status_json}'s), or the
    input with [batch_id], [seq] and [t_ms] once pressed. A tilt's body is
    [{"stick": "left"|"right", "x", "y", "hold_ms"}] (x, y in -1..1, +y up;
    20..1000 ms). [Error]: 400 bad input, 409 refused, 503 while starting. *)

val sweep : t -> unit
(** Leaves each console stopped via [slot.stop], idle past [idle_ms], or whose
    session is gone; frees the slot on failure and forgets a failed entry after
    [idle_ms]. *)

val status_json : t option -> Manual_access.caller -> Yojson.Safe.t
(** [GET /api/manual]: [access] (["off"], ["local"], ["lan"]), [allowed], and
    per console [console], [state] (["starting"], ["driving"], ["failed"]),
    [session], [watch_port], [last_press_ms] and [error], each null when
    unknown. *)
