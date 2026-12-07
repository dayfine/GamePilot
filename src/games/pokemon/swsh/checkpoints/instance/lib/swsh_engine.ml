include
  Program_engine.Make (Swsh_rules) (Swsh_plan_format)
    (Engine_event_snapshot.Zone_event_snapshot)

module Pose = Swsh_rules.Pose
module Saved = Engine_event_snapshot.Zone_event_snapshot
