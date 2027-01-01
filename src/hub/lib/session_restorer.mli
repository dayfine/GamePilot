(** Restores persistent watch sessions on Free Switch consoles
    (docs/design/Console-Watch-Session.md): on each periodic tick, scans
    configured Switch consoles and starts a detached [gamepilot console watch]
    session on any console whose claim is Free, not Off or reserved, and not
    occupied by a run or outside app, with exponential backoff on retries. *)

type timing = {
  interval_ms : int;  (** minimum interval between restorer scans *)
  start_grace_ms : int;
      (** grace wait after a start attempt before retrying if still Free *)
  initial_backoff_ms : int;  (** first retry delay after a failure *)
  max_backoff_ms : int;  (** upper bound on exponential retry backoff *)
}
(** Polling and retry timing for {!t}. *)

val default_timing : timing
(** Scans every 30 s, waits 30 s grace after a start, and backs off from 30 s up
    to 10 minutes on retries. *)

type game_steps = {
  load_consoles : unit -> (Console_config.t, string) result;
      (** loads configured consoles from [consoles.json] *)
  read_claim : string -> Console_claim.Claim.state;
      (** reads a console's claim state by console ID *)
  check_access : string -> (unit, string) result;
      (** checks whether the console is on and admitted *)
  has_active_run : Console_config.console -> bool;
      (** whether a hub or external run is active on the console *)
  has_occupant : Console_config.console -> bool;
      (** whether another process holds the console's controller board *)
  start_session : Console_config.console -> (unit, string) result;
      (** starts a detached persistent watch session on the console *)
  now_ms : unit -> int;  (** current Unix timestamp in milliseconds *)
  log : string -> unit;  (** logs restorer actions and retry delays *)
}
(** What the restorer reads and starts on configured consoles. *)

type t
(** Per-console retry state and scan schedule for session restoration. *)

val is_restorable : Console_config.console -> bool
(** Whether [console] is a Switch console with a controller board (mGBA and
    capture-only consoles keep one daemon per run). *)

val session_argv :
  console:string ->
  runs_dir:string ->
  config_path:string ->
  listen:string option ->
  string list
(** Detached [gamepilot console watch] arguments for [console], reusing
    {!Manual_session.session_argv} without [--foreground]. *)

val hub_game_steps :
  ?views:Console_view.t -> ?log:(string -> unit) -> Run_manager.t -> game_steps
(** {!game_steps} wired to the hub's {!Run_manager.t}, releasing any hub view
    daemon before starting a session. *)

val create : ?timing:timing -> game_steps -> t
(** Creates a restorer ready to scan on its first {!tick}. *)

val tick : t -> unit
(** Runs one scan when due (immediately on the first call, then every
    [interval_ms]), starting detached watch sessions for eligible Free Switch
    consoles and updating retry backoff state. *)
