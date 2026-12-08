(** What is left of a Sword and Shield walk that stopped early, for the caller
    to resume after clearing a battle or sidestepping: moved unchanged out of
    {!Screen_walk}, with the sidestep moved unchanged out of AutoStory's
    [Story_checkpoint]. *)

val legs :
  has_endpoint:bool ->
  Engine_rules.Stick_leg.t list ->
  completed:int ->
  elapsed_ms:int ->
  Engine_rules.Stick_leg.t list
(** The legs after [completed] whole ones and [elapsed_ms] of the next. A
    remainder under 250 ms is dropped, except on a last leg that ends on an
    endpoint, which keeps at least 250 ms to look for it. *)

val walk : Swsh_rules.walk -> completed:int -> elapsed_ms:int -> Swsh_rules.walk
(** The walk with its {!legs} left, no wait before it, and its earliest end
    moved up by [elapsed_ms]. *)

val after_battle :
  Swsh_rules.walk ->
  remaining:Swsh_rules.walk ->
  stopped_leg:int ->
  ridden_ms:int ->
  Swsh_rules.walk
(** What to walk after clearing a battle that stopped a walk on [stopped_leg]:
    on a free camera the rest of that leg by held time ([ridden_ms]), then the
    legs after it; on a fixed camera [remaining]. Its legs keep their headings.
*)

val sidestep_duration_ms : int
(** How long a sidestep around an obstacle is held. *)

val prepend_sidestep :
  attempt:int ->
  slide_heading_deg:float option ->
  Swsh_rules.walk ->
  (float * Swsh_rules.walk) option
(** The heading of a sidestep and the walk that starts with it: along the wall
    slide first, else 60 deg off the stalled leg, one way then the other. *)
