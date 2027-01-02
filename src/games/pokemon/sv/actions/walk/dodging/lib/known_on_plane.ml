module Estimate = Sv_place.Walk_estimate
module Frame = Sv_motion.Plane_frame

type t = {
  walk : Sv_avoid.Line_place.t;
  ground : Sv_avoid.Rock_room.points;
  plan : Sv_avoid.Planned_dodge.t;
  at_ms : float;
}

let start ?companions delays walk ~ground ~at_ms =
  {
    walk;
    ground;
    plan = Sv_avoid.Planned_dodge.start ?companions delays;
    at_ms;
  }

let with_walk t walk = { t with walk }
let with_plan t plan = { t with plan }

let corrected walk plan ~was =
  let from = Sv_motion.Walk_pose.player (Sv_avoid.Line_place.pose walk)
  and onto = Frame.of_pose was in
  Sv_avoid.Planned_dodge.carried plan ~from ~onto

let moved_on estimate t ~to_ms ~stick ~deg =
  let to_ms = Float.max t.at_ms to_ms in
  let at t_ms = Estimate.at estimate ~t_ms in
  let plan = corrected t.walk t.plan ~was:(at t.at_ms) in
  let walk = Sv_avoid.Line_place.now_at t.walk (at to_ms) ~stick ~deg in
  let plan =
    Sv_avoid.Planned_dodge.moved plan ~walk ~dt_ms:(to_ms -. t.at_ms)
  in
  { t with walk; plan; at_ms = to_ms }
