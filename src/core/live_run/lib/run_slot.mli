(** Per-console run slot inside a console's claim folder
    (docs/design/Console-Watch-Session.md, "The run slot, the lease and Stop"):
    [slot.lock] (OS file lock held for the slot's life so a crashed holder frees
    it), [slot.json] (who uses the console now), and [slot.stop] (stop request
    sentinel). *)

(** Who occupies a console's run slot. *)
type kind =
  | Run  (** An automated program run. *)
  | Hand  (** A person driving the console manually. *)

type info = private {
  kind : kind;  (** Whether the holder is a program run or a person. *)
  id : string;  (** Run ID or manual session ID. *)
  owner : string;  (** Owner who started the run or took control. *)
  pid : int;  (** PID of the process holding the slot. *)
  run_folder : string option;  (** Run output folder, when one exists. *)
  since : string;  (** UTC ISO-8601 timestamp when the slot was acquired. *)
}
(** Metadata recorded in [slot.json] for an active slot holder. *)

type handle
(** Proof that this process holds a console's run slot; only {!acquire} creates
    one. *)

(** Why {!acquire} did not take the slot. *)
type acquire_error =
  | Busy of info  (** Another holder owns the slot now. *)
  | Io of string  (** Filesystem, lock, or metadata error. *)

val kind_name : kind -> string
(** ["run"] or ["hand"]. *)

val info : handle -> info
(** Metadata of the slot this process holds. *)

val key : handle -> string
(** Console key passed to {!acquire}. *)

val root : handle -> string
(** Consoles state root folder passed to {!acquire}. *)

val acquire :
  ?run_folder:string ->
  root:string ->
  string ->
  kind:kind ->
  id:string ->
  owner:string ->
  unit ->
  (handle, acquire_error) result
(** Non-blocking acquisition of [<root>/<key>/slot.lock]. Writes [slot.json],
    clears any stale [slot.stop], and returns [Error (Busy info)] when the slot
    is already held. *)

val release : handle -> unit
(** Removes [slot.json] and [slot.stop], then unlocks and closes [slot.lock].
    Safe to call more than once; later calls are no-ops. *)

val with_slot :
  ?run_folder:string ->
  root:string ->
  string ->
  kind:kind ->
  id:string ->
  owner:string ->
  (handle -> 'a) ->
  ('a, acquire_error) result
(** Acquires the slot, runs the body, and always releases the slot on return or
    exception. *)

val read : root:string -> string -> info option
(** Active slot metadata for [<root>/<key>], or [None] when [slot.lock] is free
    (ignoring any stale [slot.json] left by a dead holder). *)

val list : root:string -> (string * info) list
(** Every console under [root] with an active slot, sorted by key. *)

val find_run : root:string -> string -> (string * info) option
(** Scans [<root>/*] and returns [(key, info)] for the console whose active slot
    holds run [id] (kind {!Run}). *)

val request_stop :
  root:string -> string -> owner:string -> (info, string) result
(** Writes [slot.stop] naming [owner] for an active slot and returns its holder;
    returns [Error] when the slot is free. *)

val stop_requested : root:string -> string -> bool
(** Whether [slot.stop] exists for [<root>/<key>]. *)

val stop_owner : root:string -> string -> string option
(** The owner recorded in [slot.stop] for [<root>/<key>], if present. *)

val clear_stop : root:string -> string -> (unit, string) result
(** Removes [slot.stop] for [<root>/<key>] if present. *)
