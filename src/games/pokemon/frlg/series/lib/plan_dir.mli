(** A program's plan folder (Engine_series.Plan_folder) with FRLG's plans loaded
    from it. *)

include module type of struct
  include Engine_series.Plan_folder
end

val route_of_options : plan_dir:string -> Run_options.t -> string option
(** The route manifest [routes/<name>.json] in [plan_dir] that [options] pick
    ([route], [starter] with [use_mail_glitch], [sweeper], or an egg's
    [species]); [None] for the default order. *)

val route_of_pairs : plan_dir:string -> (string * string) list -> string option
(** Same as {!route_of_options} for raw CLI [(key, value)] option pairs. *)

val load_plan :
  ?route:string ->
  ?retries:int ->
  ?options:Run_options.t ->
  plan_dir:string ->
  string ->
  (Pokemon_engine.Plan.t, string) result
(** The checkpoint's plan, checked (Frlg_checkpoints.Checkpoint_run.check_plan):
    [options] (default none) over an egg_rng plan's parent and egg
    (Egg_parent_plan), hunts given their time limits (Hunt_time_limit), and
    [retries] ([--retries]) in place of the plan's own. *)

val promised_before :
  ?route:string ->
  ?options:Run_options.t ->
  plan_dir:string ->
  string ->
  (Pokemon_engine.Postconditions.t option, string) result
(** What the checkpoint before it promised: its stated postconditions. *)

val first_start_promise :
  party:string ->
  Pokemon_engine.Postconditions.t option ->
  Pokemon_engine.Postconditions.t option
(** The promise a series' first checkpoint starts from: without its party when
    [--party] gives one ([party] not empty). The checkpoint before it ran
    elsewhere, and what it promised may no longer hold (a Paras promised,
    evolved since by another program); the roster given then decides. *)

val next_checkpoint :
  ?route:string ->
  ?options:Run_options.t ->
  plan_dir:string ->
  string option ->
  (Pokemon_engine.Plan.checkpoint option, string) result
(** The checkpoint of the id that follows one, from its plan; [None] for none.
*)
