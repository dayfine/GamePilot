(** Gives each RNG hunt of a plan the time limit its tries need
    ({!Hunt_defaults}), so neither a plan nor a run has to set one. *)

val fill :
  options:Run_options.t -> Pokemon_engine.Plan.t -> Pokemon_engine.Plan.t
(** The plan with a [time_limit_s] on every hunt that states none, in branches
    too, from the tries it has under the run's [options]. A limit the plan
    states stays; tries that do not read give none. *)
