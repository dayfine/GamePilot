module Pose = Pokemon_engine.Pose
module R = Grid_pose_routes.Pose_route

let place_of (w : Bdsp_steps.world) pose = R.place_of w.maps pose

let observed_of (w : Bdsp_steps.world) place faces =
  R.observed_of w.maps place faces

let at_target (w : Bdsp_steps.world) target place =
  R.at_target w.maps target place

let plan (w : Bdsp_steps.world) ~from ~facing target =
  R.plan ~costs:Bdsp_steps.leg_costs w.maps (Bdsp_steps.model w) ~from ~facing
    target

let plan_legs w ~from legs =
  Grid_pose_routes.Fixed_legs.plan (Bdsp_steps.model w) ~from legs
