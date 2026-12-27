module Sent_sticks = Sv_motion.Sent_sticks
module Walk_estimate = Sv_place.Walk_estimate
module Walk = Sv_rules.Walk_args

type t = {
  at_ms : float;
  pose : Sv_motion.Goal_walk.pose;
  before : float * float;
}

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

let find estimate ~from_ms ~until_ms =
  straight_from (Walk_estimate.sticks estimate) ~from_ms ~to_ms:until_ms
  |> Option.map (start_at estimate)
