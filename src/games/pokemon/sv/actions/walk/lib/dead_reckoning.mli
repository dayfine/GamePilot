(** Where a hold took the player, for a walk ({!Map_walk}): the read after it,
    checked against the spot the hold should have reached ({!Walk_reads}), else
    that spot, an estimate. A hold a wild battle cut counts only the ms it ran:
    the battle stops the player there. *)

val limit : int
(** Dead-reckoned spots in a row before a walk takes no position after a hold
    (2). *)

val hold_px : Stick_walk.Move_physics.t -> hold_ms:int -> float
(** The distance a hold of [hold_ms] covers at [physics]'s speed. *)

val reckon :
  Stick_walk.Move_physics.t ->
  Stick_walk.Map_leg.point ->
  heading:float ->
  hold_ms:int ->
  Stick_walk.Map_leg.point
(** [reckon physics from ~heading ~hold_ms] is [from] moved {!hold_px} along
    [heading] (degrees clockwise from north). *)

val read_near :
  Walk_reads.game_steps ->
  Stick_walk.Move_physics.t ->
  from:Stick_walk.Map_leg.point option ->
  hold_ms:int ->
  (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result
(** {!Walk_reads.read_near} within the reach of a hold of [hold_ms]: 1.5 times
    {!hold_px}, plus 25 px. *)

val read_or_reckon :
  Walk_reads.game_steps ->
  Stick_walk.Move_physics.t ->
  from:Stick_walk.Map_leg.point option ->
  heading:float ->
  hold_ms:int ->
  reckoned:int ->
  (Stick_walk.Map_leg.point option * int, Engine_run.Failure.cause) result
(** The position after a hold from [from], and the estimates in a row behind it:
    a read {!read_near} and checked ({!Walk_reads.check_reckoned}), with 0; else
    the hold's dead-reckoned end with [reckoned + 1] while [reckoned] is under
    {!limit}; else [None]. [overworld_failed] when a map won't close. *)

val read_or_reckon_map_checks : int
(** The most map checks {!read_or_reckon} opens: its read's and its check's (2).
*)

val battle_slack_px : float
(** How far off the ridden part (15 px) a read after a wild battle may lie
    before only the map check moves the walk there ({!after_battle}). *)

val after_battle :
  Walk_reads.game_steps ->
  Stick_walk.Move_physics.t ->
  from:Stick_walk.Map_leg.point option ->
  heading:float ->
  hold_ms:int ->
  reckoned:int ->
  (Stick_walk.Map_leg.point option * int, Engine_run.Failure.cause) result
(** The position after a wild battle [hold_ms] into a hold from [from], and the
    estimates in a row behind it: a read near the ridden part or from the map,
    else the map check's; failing both, the ridden part's end (an estimate), or
    [from] when no hold ran. *)

val after_battle_map_checks : int
(** The most map checks {!after_battle} opens (1). *)
