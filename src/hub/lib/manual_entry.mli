(** One console a person drives from the hub, and what its claim says of it now
    (docs/design/Hub-Manual-Control.md, "How the hub reaches the daemon"). A
    session the hub started that ends before its daemon is up is started once
    more, then fails with why. *)

type t = {
  mutable session : string;  (** the session driven *)
  ours : bool;  (** the hub started it *)
  mutable started_ms : int;  (** when it was taken or its session started *)
  mutable retried : bool;  (** its session was started a second time *)
  mutable error : string option;  (** why its session failed to come up *)
  mutable last_press_ms : int option;  (** its last tap or tilt *)
  mutable seen_up : bool;  (** its session has been seen with a daemon up *)
  mutable leaving : bool;  (** left while starting: stopped once it is up *)
  mutable driven_port : int option;  (** the daemon whose lease it holds *)
  mutable watched_ms : int option;
      (** left, its session kept for its watch page: when the page last said *)
}
(** A driven console. *)

val make :
  ?seen_up:bool -> now_ms:int -> session:string -> ours:bool -> unit -> t
(** A console just taken, nothing pressed yet. *)

type steps = {
  read_claim : unit -> Console_claim.Claim.state;  (** the console's claim *)
  session_running : unit -> bool;
      (** whether the session last started on it still runs *)
  start_error : unit -> string;  (** why that session ended *)
  start_session : unit -> (string, string) result;
      (** starts the session again: its ID *)
  now_ms : unit -> int;  (** Unix time in ms *)
  start_ms : int;  (** how long a session the hub started gets to come up *)
}
(** What a phase reads, and the restart it may do, on the console. *)

(** Where the console's session is now. *)
type phase =
  | Driving of Console_claim.Claim_record.daemon  (** its daemon is up *)
  | Starting  (** the hub's session is still coming up *)
  | Failed of string  (** the hub's session failed to come up, and why *)
  | Gone  (** it ended, or another holds the console *)

val phase : steps -> t -> phase
(** The console's phase now, restarting the hub's session once if it ended
    before its daemon was up. *)
