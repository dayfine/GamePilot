(** What a capture event ([capture], [wild_rng], [static_rng]) needs of the save
    beside its species, for {!Plan_needs}: its ball budget, and for a wild RNG
    that may run on the Switch, a lead that knows Spore. *)

val mode :
  ?shiny:bool ->
  string ->
  Json_field.obj ->
  Frlg_actions.Catch_ball_budget.catch_mode
(** The event's catch mode: its [catch_mode] arg for shiny [wild_rng] and
    [static_rng], throw-only for [capture] or non-shiny runs. *)

val balls :
  explicit_balls:bool ->
  mode:Frlg_actions.Catch_ball_budget.catch_mode ->
  Frlg_actions.Capture_plan.t ->
  int
(** The capture's ball budget: [balls] as given (in the plan or [--options]),
    else the 99% catch-probability budget ({!Frlg_actions.Catch_ball_budget}),
    else the plan's [max_balls] (an unknown species or an [Uncaught] target). *)

val spore_lead : ?shiny:bool -> string -> Json_field.obj -> Need.t option
(** The lead's Spore, move 1, for a shiny [wild_rng] that may run on the Switch
    (no [frame_model], or ["switch"]): it catches each miss
    ({!Frlg_actions.Wild_calibration_catch}). [None] for non-shiny or other
    actions. *)
