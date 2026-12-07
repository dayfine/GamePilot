(** Scores a walk plan on a tile grid: how long it takes on the game's measured
    paces, from every tile the player may start on, and whether it can go wrong.
    A held open leg may end a few tiles off, and those tiles must be safe;
    interruptions (a wild battle, someone walking about, a trainer's sight) cost
    their chance times their recovery, and a recovery that can lead back into
    itself fails the plan. The game supplies its step rules and tile risks
    ({!Score_map}), paces ({!Route_paces}), interruptions ({!Interrupt_model})
    and replanner. Tiles that move the player on their own are not modelled. *)

type replanner = Tile_pos.t list -> Scored_leg.t list option
(** A new plan from the tiles an interruption may have left the player on, or
    [None] if none exists. *)

val score :
  ?replan:replanner ->
  Score_map.t ->
  Route_paces.t ->
  Interrupt_model.t ->
  from:Tile_pos.t list ->
  goal:(Tile_pos.t -> bool) ->
  Scored_leg.t list ->
  Route_score.t
(** Scores the legs walked from any of [from] toward tiles [goal] accepts.
    Without [replan], a recovery that needs a new plan fails. *)
