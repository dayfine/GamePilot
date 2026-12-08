include
  Program_engine.Make (Bdsp_rules) (Bdsp_plan_format)
    (Engine_event_snapshot.Zone_event_snapshot)

module Pose = Bdsp_rules.Pose
module Saved = Engine_event_snapshot.Zone_event_snapshot
