(** JSON-lines ([coord.jsonl]) recorder and reader for multi-console
    coordination events.

    Records barrier arrivals, releases and aborts, ivar fills, mailbox
    transfers, and cross-console cancellations so a multi-console replay can
    reproduce live handoffs and cancellation points deterministically. *)

(** One coordination event written to [coord.jsonl]. *)
type event =
  | Barrier_arrive of {
      phase : string;  (** Name of the barrier phase. *)
      slot : string;  (** Slot that arrived at the barrier. *)
      round : int;  (** Zero-based barrier generation. *)
    }  (** A slot reached a named barrier. *)
  | Barrier_release of {
      phase : string;  (** Name of the barrier phase. *)
      round : int;  (** Zero-based barrier generation that completed. *)
      slots : string list;  (** All slots released together. *)
    }  (** Every slot arrived and the barrier released. *)
  | Barrier_abort of {
      phase : string;  (** Name of the barrier phase. *)
      round : int;  (** Zero-based barrier generation that aborted. *)
      reason : string;  (** Why the barrier was poisoned or aborted. *)
    }  (** The barrier was poisoned so waiting slots unblock. *)
  | Ivar_fill of {
      name : string;  (** Name of the ivar. *)
      value : string option;  (** Optional printable summary of the value. *)
    }  (** A producer filled an ivar. *)
  | Mailbox_send of {
      name : string;  (** Name of the mailbox. *)
      seq : int;  (** Monotonic message sequence number. *)
      value : string option;  (** Optional printable summary of the message. *)
    }  (** A producer enqueued a mailbox message. *)
  | Mailbox_recv of {
      name : string;  (** Name of the mailbox. *)
      seq : int;  (** Sequence number of the received message. *)
      slot : string;  (** Slot that consumed the message. *)
    }  (** A consumer dequeued a mailbox message. *)
  | Scope_cancel of {
      scope_id : string;  (** Identifier of the cancelled scope. *)
      target_slot : string option;  (** Slot targeted or causing the cancel. *)
      at_seq : int option;  (** Frame sequence number for replay determinism. *)
      reason : string;  (** Human-readable cancellation reason. *)
    }  (** A cancellation scope was cancelled. *)

type entry = {
  t_ms : float;  (** Elapsed milliseconds since the recorder started. *)
  event : event;  (** The coordination event that occurred. *)
}
(** One timestamped line in [coord.jsonl]. *)

type recorder
(** Thread-safe writer for [coord.jsonl] entries. *)

val create_memory : ?now_ms:(unit -> float) -> unit -> recorder
(** Creates an in-memory recorder for unit tests. *)

val create_file : ?now_ms:(unit -> float) -> string -> (recorder, string) result
(** Opens [path] for writing JSON-lines entries. *)

val record : recorder -> event -> unit
(** Appends [event] with the current elapsed timestamp; thread-safe. *)

val entries : recorder -> entry list
(** Returns all entries recorded so far in chronological order. *)

val close : recorder -> (unit, string) result
(** Flushes and closes any underlying file channel. *)

val entry_to_json : entry -> Yojson.Safe.t
(** Encodes one entry as a JSON object. *)

val entry_of_json : where:string -> Yojson.Safe.t -> (entry, string) result
(** Decodes one entry from a JSON object. *)

val encode_line : entry -> string
(** Encodes one entry as a single-line JSON string with no trailing newline. *)

val decode_line : where:string -> string -> (entry, string) result
(** Parses and decodes one JSON-lines record. *)

val read_lines : ?where:string -> string list -> (entry list, string) result
(** Decodes non-blank JSON-lines records; errors name the 1-based line number.
*)

val read_file : string -> (entry list, string) result
(** Reads and decodes all entries from a [coord.jsonl] file. *)

type replayer
(** Sequential reader over recorded entries for deterministic replay. *)

val create_replayer : entry list -> replayer
(** Creates a replayer positioned at the first entry. *)

val next_entry : replayer -> entry option
(** Advances and returns the next entry, or [None] at the end. *)

val cancel_at_seq : replayer -> scope_id:string -> slot:string -> int option
(** Returns the recorded [at_seq] for [scope_id] targeting [slot], if any. *)
