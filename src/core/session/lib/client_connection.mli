(** The client's side of one connection to the daemon: request and batch ids,
    the answers not yet taken, the latest frame with every probe's held result,
    the daemon clock, and a stop the daemon asked for. {!Session} answers the
    effects from it. *)

(** One event delivered by {!transport.recv}. *)
type event =
  | Message of Wire.message  (** A decoded JSON-RPC message from the daemon. *)
  | Idle  (** nothing arrived for a while; lets [await] check the wall clock *)
  | Closed of string  (** no more messages, with the reason *)

type transport = {
  send : Wire.message -> unit;
  recv : unit -> event;  (** blocks until the next event *)
  wall_ms : unit -> float;
      (** local clock; only used when frames stop arriving *)
}
(** Low-level message transport (TCP socket or replay log) backing a session. *)

exception Protocol_error of string
(** Raised when the daemon sends a malformed or unexpected protocol message. *)

type held = {
  batch_id : string;
  stopped_at : int;  (** the [seq] of the frame its race stopped on *)
}
(** A batch whose race stopped with no cancel: it runs on until another takes
    its place. *)

type t = {
  transport : transport;
  mutable next_id : int;
  mutable next_batch : int;
  mutable latest : Wire.frame option;
  mutable frame_wall_ms : float option;
      (** local time ([transport.wall_ms]) the latest frame came, while frames
          are due (a probe is subscribed); [None] while none are *)
  mutable load : int;  (** from the last [backend.load_state] reply *)
  mutable now : float option;
  mutable stop : string option;
      (** the reason of a [stop] the daemon sent; it stays set *)
  responses : (int, (Wire.json, Wire.error) result) Hashtbl.t;
  dones : (string, Wire.batch_done) Hashtbl.t;
  templates : (Digest.t, Effects.template_hash) Hashtbl.t;
      (** uploaded on this connection, by the MD5 of their PNG bytes *)
  point_maps : (Digest.t * Digest.t, Effects.Camera_place.map_hash) Hashtbl.t;
      (** uploaded on this connection, by the MD5s of points and descriptors *)
  mutable held : held option;
      (** the batch a [Race_held] or [Race_to_swap] left running, until a
          [Replace] or [Race_swapped] takes its place, or a [Release_held] *)
  queued : (string, unit) Hashtbl.t;
      (** the batches an [Effects.Queue] sent: their [batch_done] is dropped *)
  gaps : Wire.gap Queue.t;
      (** [gap] notifications received since the last [take_gaps] or load *)
  mutable lease_owner : string;
      (** owner label used when [Effects.renew_lease] sends [lease.acquire] *)
  mutable lease_ttl_ms : int option;
      (** default TTL used when [Effects.renew_lease] omits [ttl_ms] *)
  mutable lease_take_over : bool;
      (** every [lease.acquire] takes the lease from another holder (v1.28) *)
  mutable watch_notes : string list;
      (** the newer watch notes this daemon takes, from its [hello] (v1.35) *)
  mutable sampled : Sampled_probes.t option;
      (** the probes looked at now and then only *)
}
(** Mutable client-side state for one daemon connection. *)

val create : transport -> t
(** Creates a fresh connection state over [transport]. *)

val protocol_error : ('a, unit, string, 'b) format4 -> 'a
(** Raises {!Protocol_error} with the formatted message. *)

val decoded : ('a, string) result -> 'a
(** A daemon answer's decoded value; a decode error raises {!Protocol_error}
    with the decoder's message, into the program like every other failure of the
    connection. *)

val pump : t -> Wire.frame option
(** Takes one event from the transport; returns the frame, with the held results
    it did not repeat, if the event was one. Raises [Effects.Disconnected] when
    the transport closed. *)

val capture_stall_ms : float
(** How long a wait goes without a new frame, while a probe is subscribed,
    before {!pump_watched} calls the capture stalled. A healthy run's longest
    gap seen was 6.5 s (the daemon busy with a new probe). *)

val pump_watched : t -> Wire.frame option
(** {!pump} for a wait on frames: raises
    [Effects.Disconnected "capture stalled: ..."] when frames are due and none
    came for {!capture_stall_ms}. *)

val frames_due : t -> string list -> unit
(** After subscribing [ids]: frames are due from now, if they were not. *)

val sample : t -> rest_ms:float -> Wire.probe_spec list -> unit
(** Looks at these probes now and then ({!Sampled_probes}), from now to
    {!end_sample}, whatever the program waits on. Returns at once, unless
    another set is still going off. Raises as {!check_wait}, and
    [Effects.Rpc_error] while another set is open. *)

val end_sample : t -> unit
(** Ends it, without a wait: a look under way is finished first, and a {!sample}
    of the same probes goes on where this one was. *)

val free_of_sample : t -> Wire.probe_spec list -> unit
(** Before subscribing these: waits until an ended set that shares one of their
    ids is off, as it would take the probe along. *)

val drop_results : t -> string list -> unit
(** After unsubscribing [ids], or swapping their probes: the latest frame drops
    their results; with none left, no frames are due. *)

val pump_until : t -> (unit -> 'a option) -> 'a
(** Pumps until [ready] gives a value. *)

val take : ('k, 'v) Hashtbl.t -> 'k -> unit -> 'v option
(** Removes and returns the entry, as a [ready] for {!pump_until}. *)

val send_request : t -> Wire.call -> int
(** Sends the call with a fresh id; returns the id. *)

val result_of : (Wire.json, Wire.error) result -> Wire.json
(** The result, or [Effects.Rpc_error]. *)

val call : t -> Wire.call -> Wire.json
(** Sends the call and pumps until its answer. A plain call does not check
    {!check_wait}: the failure path a stop starts still saves and unsubscribes.
*)

val decoded_call : t -> (Wire.json -> ('a, string) result) -> Wire.call -> 'a
(** {!call}, its answer read by [decode]; one that does not decode is a
    {!Protocol_error} ({!decoded}). *)

val check_wait : ?release:(unit -> unit) -> t -> unit
(** Raises [Effects.Stop_requested] once the daemon sent a [stop], and
    [Effects.Rpc_error] once when it refused the sampled set, after [release].
    Every wait on the game ([submit], [race], [await]) calls it before each
    event it takes. *)
