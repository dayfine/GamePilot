module Sent_sticks = Sv_motion.Sent_sticks
module Walk_estimate = Sv_place.Walk_estimate
module Walk = Sv_rules.Walk_args

type t = {
  at_ms : float;
  pose : Sv_motion.Goal_walk.pose;
  before : float * float;
}

let limits estimate =
  Sv_motion.Loop_limits.of_delays (Walk_estimate.delays estimate)

let straight_from sent ~from_ms ~to_ms =
  let rec first at_ms : Walk.stick_move list -> float option = function
    | m :: rest when m.right_stick <> (0., 0.) ->
        first (at_ms +. float_of_int m.hold_ms) rest
    | _ :: _ -> Some at_ms
    | [] -> None
  in
  first from_ms (Sent_sticks.between sent ~from_ms ~to_ms)

let start_at estimate at_ms =
  {
    at_ms;
    pose = Walk_estimate.at estimate ~t_ms:at_ms;
    before = Sent_sticks.left_until (Walk_estimate.sticks estimate) at_ms;
  }

(* Half a second of running turned by 30 degrees ends about this far from where
   it would have ended straight on. *)
let elsewhere = 0.25

let holds estimate ~at_ms (pose : Sv_motion.Goal_walk.pose) =
  let there = Walk_estimate.at estimate ~t_ms:at_ms in
  Float.hypot (there.x -. pose.x) (there.y -. pose.y) <= elsewhere

let is_begun estimate ~t_ms ~at_ms =
  t_ms >= at_ms +. (limits estimate).taken_by_ms

let find estimate ~from_ms ~until_ms =
  straight_from (Walk_estimate.sticks estimate) ~from_ms ~to_ms:until_ms
  |> Option.map (start_at estimate)

(* A smaller turn waits for the next stretch, avoiding right-stick chatter on
   minor frame-to-frame heading jitter. *)
let least_turn_deg = 10.

let leads_elsewhere estimate ~t_ms heading =
  let { Sv_motion.Loop_limits.on_one_picture_ms; _ } = limits estimate in
  let then_ =
    Sv_place.Walk_estimate.at estimate ~t_ms:(t_ms +. on_one_picture_ms)
  in
  Float.abs (Sv_rules.Goal_route.wrap (heading -. then_.heading))
  >= least_turn_deg

let runs_out estimate ~t_ms =
  let { Sv_motion.Loop_limits.runs_out_ms; _ } = limits estimate in
  let sticks = Sv_place.Walk_estimate.sticks estimate in
  Sv_motion.Sent_sticks.stands_within sticks ~from_ms:t_ms ~ms:runs_out_ms
