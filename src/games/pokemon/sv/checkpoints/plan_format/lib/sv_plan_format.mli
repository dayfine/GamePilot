(** How SV's plans write {!Sv_rules}: zones
    ({!Engine_plan_format.Zone_pose_decode}), SV's own event kinds, and empty
    postconditions. *)

include Engine_plan_format.Plan_format.PLAN_FORMAT with module T = Sv_rules
