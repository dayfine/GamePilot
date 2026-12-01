(** The checkpoint engine applied to SwSh's rules ({!Swsh_rules}), plan format
    ({!Swsh_plan_format}) and event snapshot ({!Swsh_event_snapshot}). *)

include module type of
    Program_engine.Make (Swsh_rules) (Swsh_plan_format) (Swsh_event_snapshot)

module Pose = Swsh_rules.Pose
(** {!Swsh_rules.Pose}: where the player stands. *)

module Saved = Swsh_event_snapshot
(** {!Swsh_event_snapshot}: what a run keeps beside an event's state. *)
