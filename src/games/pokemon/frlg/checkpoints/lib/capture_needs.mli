(** What a capture event ([capture], [wild_rng], [static_rng]) needs of the save
    beside its species, for {!Plan_needs}: its ball budget, and for a wild RNG
    that may run on the Switch, a lead that knows Spore. *)

val mode : string -> Json_field.obj -> Frlg_actions.Catch_ball_budget.catch_mode
(** The event's catch mode: its [catch_mode] arg for [wild_rng] and
    [static_rng], throw-only for [capture]. *)

val balls :
  explicit_balls:bool ->
  mode:Frlg_actions.Catch_ball_budget.catch_mode ->
  Frlg_actions.Capture_plan.t ->
  int
(** The capture's ball budget (after --options overrides): an explicit [balls]
    in the plan or [--options balls=N] is respected verbatim; when [balls] is
    omitted, the Gen 3 99% catch-probability budget from the species, ball and
    catch mode ({!Frlg_actions.Catch_ball_budget}), falling back to the plan's
    [max_balls] for unknown species or [Uncaught] targets. *)

val spore_lead : string -> Json_field.obj -> Need.t option
(** A [wild_rng] that may run on the Switch (no [frame_model], or ["switch"])
    catches each miss with the lead's Spore, move 1
    ({!Frlg_actions.Wild_calibration_catch}): the lead must know it there.
    [None] for another action, or a wild RNG on mGBA, whose misses are not
    caught. *)
