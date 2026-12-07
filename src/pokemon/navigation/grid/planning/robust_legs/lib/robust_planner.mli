(** Plans walks whose open legs may go a tile short or long: a leg to a wall
    ends where the player stops; an open leg is walked for its tiles' worth of
    time and may end a few tiles either way. The plan reaches the goal from
    every place the player may be. {!Robust_model.of_step_model} turns the leg
    planner's {!Grid_planning.Step_model} into this planner's {!Robust_model}.
*)

val plan :
  ?costs:Robust_costs.t ->
  'state Robust_model.t ->
  from:'state list ->
  at_goal:('state -> bool) ->
  'state Robust_leg.t list option
(** The cheapest legs from any of [from] to places all satisfying [at_goal],
    even if each open leg ends up to its error off; like open legs joined
    ({!Robust_leg.consolidate}). [None] if none is found in
    {!Robust_costs.t.max_searched} sets. [costs]: {!Robust_costs.default}. *)

val cost :
  ?costs:Robust_costs.t ->
  'state Robust_model.t ->
  from:'state list ->
  'state Robust_leg.t list ->
  int
(** What {!plan} charges for walking the legs from any of [from], each leg from
    the places the one before may end on ({!Robust_leg.t.after}). A leg it would
    not plan costs its tiles and legs without wild or wander tiles. *)
