(** The checkpoint engine applied to SV's rules ({!Sv_rules}), plan format
    ({!Sv_plan_format}) and event snapshot ({!Sv_event_snapshot}). *)

include module type of
    Program_engine.Make (Sv_rules) (Sv_plan_format) (Sv_event_snapshot)

module Pose = Sv_rules.Pose
(** {!Sv_rules.Pose}: where the player stands. *)

module Saved = Sv_event_snapshot
(** {!Sv_event_snapshot}: what a run keeps beside an event's state. *)
