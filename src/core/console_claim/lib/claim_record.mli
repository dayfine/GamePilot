(** What a console's claim folder holds, as values and as JSON
    (docs/design/Console-Control.md, "The console's claim"): who holds the
    console ([claim.json]), the daemon it runs now, and the history of changes
    ([history.jsonl]). *)

(** What holds the console. *)
type kind =
  | Run  (** a program run *)
  | Session  (** a console session: a daemon with no program *)

type daemon = {
  pid : int;
  port : int;  (** the daemon's RPC port *)
  watch_port : int option;  (** its watch page's, on this machine *)
  watch_token : string option;  (** Stop's token, so any Stop can release *)
  log_dir : string;  (** the folder with the daemon's output and wire log *)
  daemon_mtime : float option;
      (** the daemon binary's mtime when started; [None] in older claims *)
}
(** The daemon a holder runs now: where to reach it and stop it. *)

type holder = {
  kind : kind;
  id : string;  (** the run's or session's ID *)
  owner : string;  (** who started it ({!Owner.current}) *)
  pid : int;  (** the holder process *)
  since_ms : int;  (** Unix time in ms *)
  daemon : daemon option;  (** none between checkpoints *)
  args : string list;
      (** a session's [console watch] flags; [[]] for a run, and in a claim
          written before the field *)
}
(** Who holds the console: [claim.json]. *)

(** A change in who holds the console. *)
type event =
  | Taken of holder  (** the holder took the console *)
  | Released of holder  (** the holder gave it up *)
  | Stop_asked of { id : string; owner : string }
      (** [owner] asked holder [id] to stop *)
  | Forced of { id : string; owner : string }
      (** holder [id] did not stop and [owner]'s stop killed it *)
  | Turned_off of { owner : string; note : string }
      (** [owner] turned the console off, saying why *)
  | Turned_on of { owner : string }  (** [owner] turned it back on *)
  | Reserved of { for_owner : string; owner : string; note : string }
      (** [owner] lent the console to [for_owner] alone *)
  | Reservation_ended of { owner : string }  (** [owner] ended the loan *)
  | Overridden of { owner : string; for_owner : string }
      (** [owner] used a console reserved for [for_owner] anyway *)
  | Keepawake_set of { owner : string; on : bool; seconds : int; key : string }
      (** [owner] turned keep-awake on (pressing [key] after [seconds] idle) or
          off, until the next run *)

type line = { t_ms : int; event : event }
(** One line of [history.jsonl]. *)

val kind_name : kind -> string
(** ["run"] or ["session"]. *)

val holder_json : holder -> Yojson.Safe.t
(** [claim.json]'s content. *)

val holder_of_json : Yojson.Safe.t -> (holder, string) result
(** {!holder_json} read back; [Error] names the missing or wrong field. *)

val line_json : line -> Yojson.Safe.t
(** One history line. *)

val line_of_json : Yojson.Safe.t -> (line, string) result
(** {!line_json} read back. *)

val describe : event -> string
(** The event in a line of text, as [gamepilot console status] shows it. *)
