(** Where a checkpoint declares the player ends, for the end check after its
    last event (the runner's [end_at], as a [Pose.Grid]). Checkpoints chain, so
    a passing end is saved as the next start: the end is the next checkpoint's
    [start], else the last event's grid [declared_after] or target. A
    postcondition [position] wins, as in the C++ end check
    ([Pokemon/AutoStory/Pokemon_StoryPostconditionCheck.cpp]); the caller picks
    it. *)

open Pokemon_engine

val declared :
  next:Plan.checkpoint option ->
  Plan.checkpoint ->
  Pokemon_rules.Pose.grid option
(** [None] when neither the next checkpoint nor the last event names a grid
    pose. *)
