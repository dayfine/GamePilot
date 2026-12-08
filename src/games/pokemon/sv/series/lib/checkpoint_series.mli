(** Shared Switch checkpoint-series helpers for Scarlet/Violet programs: plan
    loading and validation, daemon-run outcome adapters, and the single-run
    testing series runner over {!Live_run.Switch_series} and {!Sv_engine}. *)

type 'a program = {
  name : string;  (** Program name used in single-run policy error messages. *)
  expectation : Switch.Initial_screen.expectation;
      (** Screen expected before an attempt starts. *)
  allow_save_end : bool;
      (** Whether [--save-after-pass] saves at a passing checkpoint end. *)
  prepare : Run_options.t -> ('a, string) result;
      (** Validates program options and loads run-time inputs. *)
  check_plan : Sv_engine.Plan.t -> (unit, string) result;
      (** Validates one decoded checkpoint plan before the console moves. *)
  make_game : log:(string -> unit) -> picture:Wire.box -> 'a -> Sv_engine.Game.t;
      (** Builds the SV engine game record for one checkpoint attempt. *)
}
(** Program-specific hooks supplied to {!run_series}. *)

val read_plan : string -> (Sv_engine.Plan.t, string) result
(** Loads one plan file and verifies that its game is ["sv"]. *)

val load_plan : plan_dir:string -> string -> (Sv_engine.Plan.t, string) result
(** Loads [<plan_dir>/<id>.plan.json] and checks that its checkpoint ID matches
    [id]. *)

val load_title : plan_dir:string -> string -> (string * string, string) result
(** Loads [<plan_dir>/<id>.plan.json] and returns [(id, title)] for the guide.
*)

val check_plans :
  (Sv_engine.Plan.t -> (unit, string) result) ->
  Sv_engine.Plan.t list ->
  (unit, string) result
(** Runs [check_plan] across every plan in order, stopping at the first error.
*)

val failed :
  repeats:bool ->
  at:string ->
  reason:string ->
  ('a, Live_run.Daemon_run.failed) result
(** Wraps a failure location, reason, and repeatability flag as a daemon-run
    error. *)

val result_of :
  (unit, Live_run.Daemon_run.failed) result -> (unit, string * string) result
(** Converts a daemon-run outcome to the [(at, reason)] error pair expected by
    {!Live_run.Switch_series}. *)

val trial_of :
  (unit, Live_run.Daemon_run.failed) result -> Engine_run.Checkpoint_trials.run
(** Converts a daemon-run outcome to a checkpoint trial verdict. *)

val of_engine_result :
  (unit, Sv_engine.Failure.t) result ->
  (unit, Live_run.Daemon_run.failed) result
(** Converts an {!Sv_engine} run result to a daemon-run outcome. *)

val single_run_policy :
  program_name:string ->
  int option ->
  (Engine_run.Checkpoint_trials.policy, string) result
(** Builds a testing trial policy and rejects [--runs] values other than [1]. *)

val run_series :
  'a program ->
  program:(string * string) list ->
  options:Run_options.t ->
  viewport:(string option, string) result ->
  string ->
  unit Run_flags.flags ->
  (int, string) result
(** Validates flags, options, and plans, then runs a single-attempt testing
    series for [prog] on a Switch console. *)
