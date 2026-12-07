(** Who holds a console (docs/design/Console-Control.md, "The console's claim"):
    a folder [<root>/<key>/] with [claim.json] (the holder), [claim.lock]
    (locked by the holder process while it holds the console, so a holder that
    died frees it), [history.jsonl] and the [stop] request. The hub, the CLI and
    the watch page all read and change a console's state through here. *)

type held
(** A claim this process holds. Only {!take} makes one, so a function that needs
    the console's hardware can ask for it in its type. *)

type view = {
  key : string;
  holder : Claim_record.holder;
  stop_asked_by : string option;  (** the owner who asked it to stop *)
}
(** A held claim as anyone reads it. *)

(** A console's claim as anyone reads it. *)
type state =
  | Free  (** no holder, or the holder died *)
  | Held of view  (** its holder *)
  | Held_unread of string
      (** a live holder whose [claim.json] could not be read (it is being
          written, or it is damaged): why *)

val key_of_console : string -> (string, string) result
(** The key for a configured console: its ID; [Error] for an empty ID or one
    with a path separator. *)

val key_of_serial : string -> string
(** The key for hardware that is not configured: ["serial-"] and a digest of its
    controller's serial port. *)

val default_root : unit -> string
(** [$GAMEPILOT_RUNS/.consoles]. *)

val take :
  ?args:string list ->
  root:string ->
  string ->
  kind:Claim_record.kind ->
  id:string ->
  owner:string ->
  (held, string) result
(** Takes the console's claim, or [Error] naming who holds it (also when this
    process already holds it). Clears an old stop request and records the change
    in the history. [args] (default none): a session's own flags, recorded in
    the holder. *)

val holder : held -> Claim_record.holder
(** Who holds it: this process, as {!take} recorded. *)

val left_behind : held -> Claim_record.holder option
(** The holder whose [claim.json] {!take} found: one that died without releasing
    the console, whose daemon may still run. *)

val held_key : held -> string
(** The console's key, as {!take} was given it. *)

val held_root : held -> string
(** The claims folder {!take} was given. *)

val set_daemon : held -> Claim_record.daemon option -> (unit, string) result
(** Records the daemon the holder runs now, or none between daemons. *)

val stop_requested : held -> bool
(** Whether anyone asked the holder to stop ({!request_stop}). *)

val release : held -> unit
(** Gives the console up: the history records it, [claim.json] and the stop
    request go, and the lock is freed. *)

val read : root:string -> string -> state
(** The console's claim now. A console whose lock is held never reads as
    {!Free}. *)

val list : root:string -> (string * state) list
(** Every console under [root] that is not {!Free}, by key. *)

val find_run : root:string -> string -> view option
(** The console a run ID holds, if the run is still going. *)

val request_stop :
  root:string -> string -> owner:string -> (Claim_record.holder, string) result
(** Asks the console's holder to stop, as [owner]; returns the holder, whose
    daemon's Stop token lets the caller release the buttons at once. [Error]
    when the console is free or its claim cannot be read. *)

val ask_stop : held -> owner:string -> unit
(** The holder's own stop request (Ctrl-C in its terminal, the watch page's
    Stop), recorded as {!request_stop}'s; nothing when one is already asked. *)

val record :
  root:string -> string -> Claim_record.event -> (unit, string) result
(** Adds a line to the console's history, making its folder if needed. *)

val record_forced :
  root:string -> string -> id:string -> owner:string -> (unit, string) result
(** Records in the console's history that [owner]'s stop killed holder [id]. *)

val history : root:string -> string -> (Claim_record.line list, string) result
(** The console's history, oldest first. *)
