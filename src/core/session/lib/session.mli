(** The scheduler shared by every handler that speaks the wire protocol.

    It owns the client side of a session (request ids, batch ids, the latest
    frame, the daemon clock, the templates and point maps uploaded on the
    connection) and answers the effects from a {!transport}. The real handler's
    transport is a socket plus a reader thread; the replay handler's transport
    is a recorded wire log. Both see the same scheduler, so a replay takes the
    same decisions the live run took. *)

(** One event delivered by {!transport.recv}. *)
type event = Client_connection.event =
  | Message of Wire.message
  | Idle  (** nothing arrived for a while; lets [await] check the wall clock *)
  | Closed of string  (** no more messages, with the reason *)

type transport = Client_connection.transport = {
  send : Wire.message -> unit;
  recv : unit -> event;  (** blocks until the next event *)
  wall_ms : unit -> float;
      (** local clock; only used when frames stop arriving *)
}
(** Low-level message transport (TCP socket or replay log) backing a session. *)

exception Protocol_error of string
(** The other side broke the protocol (e.g. sent a request to the client, or an
    answer that does not decode). *)

val stall_slack_ms : float
(** [await] also times out when [timeout_ms] plus this much local time passed
    without frames reaching the deadline (frames stalled). *)

val capture_stall_ms : float
(** [await] and [race] raise [Effects.Disconnected "capture stalled: ..."] when
    no new frame came for this much local time while a probe is subscribed. *)

val client_name : string
(** Sent in [hello]. *)

val run :
  ?client:string ->
  ?run:Wire.Hello_run.t ->
  ?lease:string * int option ->
  ?take_over:bool ->
  transport ->
  (unit -> 'a) ->
  'a
(** Sends [hello] (as [client], default {!client_name}; [run] routes the
    connection's records on a shared daemon), takes [lease] when given
    ([take_over]: from another holder), then handles effects. Raises
    [Effects.Rpc_error], [Effects.Disconnected] or [Protocol_error]. *)

val run_with_backend :
  ?client:string ->
  ?run:Wire.Hello_run.t ->
  ?lease:string * int option ->
  ?take_over:bool ->
  transport ->
  (Wire.backend -> 'a) ->
  'a
(** {!run}, the program given what the daemon drives (its [hello]'s [backend]:
    the frame, where the game picture sits in it). *)
