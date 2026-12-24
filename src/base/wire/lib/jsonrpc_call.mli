(** JSON-RPC calls by method: what a client asks the daemon to do, and each
    call's params on the wire. Moved unchanged out of {!Jsonrpc}, which reads
    and writes the envelope around them. *)

type json = Yojson.Safe.t
(** A call's params object. *)

(** A request's method and its params: what a client asks the daemon to do. *)
type call =
  | Hello of { protocol : int; client : string; run : Hello_run.t option }
      (** [hello]: the protocol version the client speaks and its name, which
          the daemon shows in [status] and the lease; with [run] (v1.29), the
          folder its records go to *)
  | Load_state of { path : string }
      (** [backend.load_state]: load the emulator save state at [path] *)
  | Reset
      (** [backend.reset]: power-cycle the emulator (mGBA only), holding at the
          first frame after *)
  | Save_state of { path : string }
      (** [backend.save_state]: save the emulator's state to [path] *)
  | Save_frame of { path : string }
      (** [backend.save_frame]: save the current frame as a PNG at [path] *)
  | Upload_template of { png : string }
      (** [probe.upload_template]: a template image's PNG bytes (base64 on the
          wire), for template probes to match against *)
  | Upload_point_map of { points : string; descriptors : string }
      (** [probe.upload_point_map] (v1.33): a map of n 3D points, as the bytes
          of n x 3 little-endian float32 and of n x 128 SIFT descriptors (base64
          on the wire) *)
  | Subscribe of Probe.probe_spec list
      (** [subscribe]: start running these probes on every frame *)
  | Unsubscribe of string list
      (** [unsubscribe]: stop the probes with these ids *)
  | Submit of {
      batch_id : string;
      start_at_t_ms : float option;
      commands : Command.command list;
    }
      (** [submit]: queue a batch of commands, named [batch_id] in its
          [batch_done], starting no earlier than [start_at_t_ms] on the daemon
          clock when given (v1.21) *)
  | Cancel  (** [cancel]: drop every queued batch and release every button *)
  | Cancel_then of { batch_id : string; commands : Command.command list }
      (** [cancel] with [then]: drop the queued batches and run this one in
          their place, at once *)
  | Status  (** [status]: ask for the daemon's health ({!Daemon_status.t}) *)
  | Lease_acquire of { owner : string; ttl_ms : int option; take_over : bool }
      (** [lease.acquire]: take the input lease under the label [owner], for
          [ttl_ms] without input (the daemon's default when absent); with
          [take_over] (v1.28) from whoever holds it, rather than be refused *)
  | Lease_release  (** [lease.release]: give the input lease back *)
  | Shutdown
      (** [shutdown] (v1.23): release every button and end the daemon; its
          holder's way to stop it on every platform *)
  | Keepawake_set of { seconds : int; key : string }
      (** [keepawake.set] (v1.26): the console's holder says which keep-awake is
          in force: after [seconds] with no input (0 = off), press [key] (a
          button, or ["RStickNudge"]) *)
  | Viewport_set of { viewport : string }
      (** [viewport.set] (v1.29): where the game picture sits from now on, as
          the daemon's [--viewport] takes it *)

val method_name : call -> string
(** The call's method on the wire, e.g. ["backend.load_state"]. *)

val call_of_json : string -> json -> (call, string) result
(** The call named by a request's method, read from its params; an unknown
    method or malformed params is an [Error]. *)

val params_of_call : call -> json
(** The call's params object, as {!call_of_json} reads it. *)
