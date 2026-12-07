(** What a checkpoint's plan needs of the save before its first event, derived
    from its events' args, for the pre-flight ({!Preflight}): the members, moves
    and badges its actions use, the money and bag items no earlier event of its
    own brings, what the checkpoint before it promised, and the place. *)

val needs :
  ?options:Run_options.t ->
  Frlg_actions.Mart_plan.stocks ->
  before:Pokemon_engine.Postconditions.t option ->
  Pokemon_engine.Plan.t ->
  (Need.t list, string) result
(** What the save must hold for the plan's first event, in the table's order,
    with the [--options] overrides ([ball], [balls]) applied. [Error] for a plan
    arg that does not decode. *)
