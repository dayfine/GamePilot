(** What a capture event ([capture], [wild_rng], [static_rng]) needs of the save
    beside its species, for {!Plan_needs}: its ball budget, for a wild RNG that
    may run on the Switch a lead that knows Spore, for a roamer's [static_rng] a
    Repel, and the Rare Candies a Switch calibration may use. *)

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
    else 5 (an unknown species or an [Uncaught] target). *)

val check_calibration_catch :
  options:Run_options.t ->
  shiny:bool ->
  where:string ->
  string ->
  Json_field.obj ->
  (unit, string) result
(** Whether a shiny [wild_rng]'s ["calibration_catch"] reads and fits its other
    args ({!Frlg_actions.Wild_calibration_catch.decode}); [Ok] for other
    actions. *)

val spore_lead :
  ?options:Run_options.t ->
  ?shiny:bool ->
  string ->
  Json_field.obj ->
  Need.t option
(** The lead's Spore, move 1, for a shiny [wild_rng] that may run on the Switch
    (no [frame_model], or ["switch"]): it catches each miss
    ({!Frlg_actions.Wild_calibration_catch}). [None] for non-shiny or other
    actions, and with ["calibration_catch": "throw_only"]. *)

val roamer_repel :
  options:Run_options.t -> string -> Json_field.obj -> Need.t option
(** One of the Repels a roamer's [static_rng] may use at Route 1
    ({!Frlg_actions.Roamer_repel.of_args}): {!Need.Any_item}, as the search
    takes whichever the bag holds. [None] for other actions, other targets or a
    ["repel"] that is no string. *)

val calibration_candies :
  options:Run_options.t -> string -> Json_field.obj -> Need.t option
(** The Rare Candies a [static_rng], [gift_rng] or [wild_rng] that may run on
    the Switch may use on a miss ({!Frlg_actions.Calibration_candies}, when
    above 0): the soft reset gives them back, but the bag must hold them. *)

val add_extra :
  options:Run_options.t ->
  shiny:bool ->
  string ->
  Json_field.obj ->
  Need.t list ->
  Need.t list
(** The event's needs beyond balls and species ({!spore_lead}, {!roamer_repel}
    and {!calibration_candies}) added to [known] (newest first), each need once:
    the Spore lead is the first wild RNG's that asks for it. *)

val counted_as : string -> string
(** The action whose needs an action has: ["capture"] for ["roamer_catch"] (its
    species joins, its ball budget all thrown), else the action itself. *)
