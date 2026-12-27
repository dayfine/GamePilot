module Estimate = Sv_place.Walk_estimate
module Frame = Sv_motion.Plane_frame

type t = {
  gap : Sv_avoid.Line_place.t;
  ground : Sv_avoid.Rock_room.points;
  plan : Sv_avoid.Planned_dodge.t;
  at_ms : float;
}

let start delays gap ~ground ~at_ms =
  { gap; ground; plan = Sv_avoid.Planned_dodge.start delays; at_ms }

let with_gap t gap = { t with gap }
let with_plan t plan = { t with plan }

(* The Pokémon move with the player's error: see the interface. *)
let corrected gap plan ~was =
  let from = Sv_motion.Walk_pose.player (Sv_avoid.Line_place.pose gap)
  and onto = Frame.of_pose was in
  Sv_avoid.Planned_dodge.carried plan ~from ~onto

let moved_on estimate t ~to_ms ~stick ~deg =
  let to_ms = Float.max t.at_ms to_ms in
  let at t_ms = Estimate.at estimate ~t_ms in
  let plan = corrected t.gap t.plan ~was:(at t.at_ms) in
  let gap = Sv_avoid.Line_place.now_at t.gap (at to_ms) ~stick ~deg in
  let plan =
    Sv_avoid.Planned_dodge.moved plan ~walk:gap ~dt_ms:(to_ms -. t.at_ms)
  in
  { t with gap; plan; at_ms = to_ms }
