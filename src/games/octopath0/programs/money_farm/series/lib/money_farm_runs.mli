(** Series runner for [octopath0.money_farm] over {!Live_run.Switch_series}: one
    checkpoint, which farms until the options' goal is met. *)

val load_title : plan_dir:string -> string -> (string * string, string) result
(** A checkpoint's [(id, title)], for the guide. *)

val goal_of :
  Run_options.t -> (Octopath0_money_farm.Money_farm.goal, string) result
(** The goal of [--options rounds=N] and [money=M]. *)

val run_series :
  program:(string * string) list ->
  options:Run_options.t ->
  viewport:(string option, string) result ->
  string ->
  unit Run_flags.flags ->
  (int, string) result
(** Runs the plan folder's checkpoint; the exit code. The game must stand on the
    ship south of the island. *)
