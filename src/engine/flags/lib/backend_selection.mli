(** Resolving [gamepilot run]'s [--backend] and device flags into a
    {!Live_run.Daemon_process.backend}. *)

val select :
  backend:string ->
  mgba_port:int ->
  serial:string option ->
  capture:string option ->
  fourcc:string option ->
  replay:string option ->
  close_game:bool ->
  Engine_run.Checkpoint_trials.mode ->
  (Live_run.Daemon_process.backend, string) result
(** Validates the backend/device combination for [mode] and builds the daemon
    backend. *)
