let plan w ~from legs =
  Grid_pose_routes.Fixed_legs.plan (Frlg_steps.model w) ~from legs
