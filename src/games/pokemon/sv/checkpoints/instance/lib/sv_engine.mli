(** The checkpoint engine applied to SV's rules ({!Sv_rules}), plan format
    ({!Sv_plan_format}) and event snapshot
    ({!Engine_event_snapshot.Zone_event_snapshot}). *)

include module type of
    Program_engine.Make (Sv_rules) (Sv_plan_format)
      (Engine_event_snapshot.Zone_event_snapshot)

module Pose = Sv_rules.Pose
(** {!Sv_rules.Pose}: where the player stands. *)

module Saved = Engine_event_snapshot.Zone_event_snapshot
(** {!Engine_event_snapshot.Zone_event_snapshot}: what a run keeps beside an
    event's state. *)
