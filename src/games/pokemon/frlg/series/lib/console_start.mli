(** Where a run on the console (no save state) starts. In order: the end carried
    from the checkpoint before it in this series ([carried]), the declared start
    when its kept frame proved the place ([proven]), the place the console's
    last save stands ({!Last_end}). With none the position is unknown, and the
    start check fails rather than taking the start as holding, but for a start
    anywhere outdoors (Frlg_checkpoints.Checkpoint_run.run's [assume_start]). *)

open Pokemon_engine

val keep_frames :
  carried:Pose.observed option ->
  last_end:Pose.observed option ->
  Pose.t option ->
  bool
(** Whether the known position (carried, else the last end) stands on the
    declared start: only then is a frame read at the start kept as the start's.
*)

val next_starts_at_end : end_at:Pose.grid option -> Pose.t option -> bool
(** Whether the frame at this checkpoint's end can be kept as the start of the
    next one (its [start]): not when its plan declares another end, nor for a
    start anywhere, which looks different from each save. *)

val position :
  carried:Pose.observed option ->
  proven:bool ->
  last_end:Pose.observed option ->
  Pose.observed option
(** The position to start from; [None] with [proven] means the declared start,
    and without it, unknown. *)
