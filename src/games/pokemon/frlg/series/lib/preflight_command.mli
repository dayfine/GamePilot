(** [gamepilot run PROGRAM|DIR/PLANS --preflight --from ID]: the pre-flight of a
    save (Frlg_checkpoints.Preflight). Back to the last save, then what the
    first checkpoint's plan needs and the place read and printed as a table, in
    a run folder of its own ("<ID>-preflight"), run as a shadow plan
    (Frlg_checkpoints.Shadow_plan) through the checkpoint runner. *)

type setup = {
  states : string;
  runs_dir : string;
  daemon : string;
  target : Daemon_process.target;
      (** The console, its claim held by the command (Console_hold). *)
  viewport : string option;
      (** The Switch daemon's --viewport: the program's
          (Program_registry.check_viewport). *)
  home_tile : Switch.Home_screen.tile_color option;
      (** The game's Switch HOME tile colour, when known. *)
  options : Run_options.t;
      (** The program's [--options] overrides, forwarded to
          {!Frlg_checkpoints.Preflight.needs}. *)
  info : Run_record.info;
  watch : Daemon_process.watch option;
  party_save : Census_cache.save option;
      (** The console's save, whose kept party (Party_upkeep) the party read
          uses and keeps; [None] on mGBA. *)
  full_party_read : bool;
      (** --full-party-read: read every member, the kept party unused. *)
}
(** Shared daemon, target, and option setup for pre-flight and [--make-room]. *)

val reload :
  setup ->
  picture:Wire.box ->
  expectation:Switch.Initial_screen.expectation ->
  string ->
  (string -> unit) ->
  (unit, string) result
(** Back to what the save holds for checkpoint [id]: its start state on mGBA; on
    the Switch, {!Switch.Initial_screen.check} against [expectation] over
    [picture] followed by the soft reset. In the effect context. *)

val run_session :
  setup ->
  Run_record.t ->
  checkpoint:string ->
  failed:(Daemon_run.failed -> 'o) ->
  (Wire.backend -> 'o) ->
  'o
(** Runs the live session for [checkpoint] in [record]: connects through
    {!Live_run.Daemon_run.run_attached} when [setup.target] is an attached
    session, else starts a per-run daemon via {!Live_run.Daemon_run.with_daemon}
    and {!Live_run.Daemon_run.run_live}. *)

val with_run_log :
  Run_record.t -> finish:('a option -> unit) -> ((string -> unit) -> 'a) -> unit
(** Opens the run's story log, passes the logger to [body], closes the log, and
    always calls [finish] ([Some] outcome, or [None] if aborted). *)

val chain_plans :
  ?route:string ->
  options:Run_options.t ->
  plan_dir:string ->
  from_id:string ->
  to_id:string option ->
  unit ->
  (Pokemon_engine.Plan.t list, string) result
(** The plans from [from_id] through [to_id] (or the folder's end), loaded with
    [options] and [route] (default {!Plan_dir.route_of_options}). *)

val needs :
  ?route:string ->
  options:Run_options.t ->
  plan_dir:string ->
  to_id:string option ->
  string ->
  ( Frlg_checkpoints.Preflight.need list * Frlg_checkpoints.Party_room.need,
    string )
  result
(** What the save needs at [from_id] and the party room over [from_id] through
    [to_id], following [route] (default {!Plan_dir.route_of_options}). *)

val run :
  ?route:string ->
  plan_dir:string ->
  from_id:string ->
  ?to_id:string ->
  setup ->
  (int, string) result
(** The pre-flight of [from_id] over [route] (default
    {!Plan_dir.route_of_options}); party room is judged through [to_id]
    ({!chain_plans}). Exit code 1 on a mismatch or a need not read. *)
