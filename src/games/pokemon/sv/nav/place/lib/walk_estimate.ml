type tilt_at = { at_ms : float; tilt : float }

type t = {
  delays : Sv_motion.Loop_delays.t;
  motion : Sv_motion.Motion.t;
  sent : Sv_motion.Sent_sticks.t;
  belief : Place_belief.t;
  tilt_at : tilt_at;
  tilt_known_ms : float;
  tilt_read_from_ms : float;  (** no older picture tells the tilt *)
}

let usual_tilt = 24.
let lowered_tilt = 36.
let level_tilt = 15.

let start delays motion ~tilt pose =
  {
    delays;
    motion;
    sent = Sv_motion.Sent_sticks.none;
    belief = Place_belief.start ~t_ms:0. pose;
    tilt_at = { at_ms = 0.; tilt };
    tilt_known_ms = 0.;
    tilt_read_from_ms = Float.neg_infinity;
  }

let delays t = t.delays
let motion t = t.motion
let sticks t = t.sent
let for_belief { motion; sent; _ } : Place_belief.sticks = { motion; sent }
let at t ~t_ms = Place_belief.at (for_belief t) t.belief ~t_ms
let origin = Sv_motion.Walk_pose.origin

(* Both run from one place, so a place read since [asked_ms] moves both. *)
let reckoned t ~asked_ms ~start_ms ~now_ms : Sv_motion.Goal_walk.pose =
  let run sent ~to_ms =
    Sv_motion.Sent_sticks.run_on sent t.motion ~from_ms:asked_ms origin ~to_ms
  in
  let then_ =
    run (Sv_motion.Sent_sticks.asked_by t.sent asked_ms) ~to_ms:start_ms
  and ran = run t.sent ~to_ms:now_ms
  and now = at t ~t_ms:now_ms in
  let y, x =
    Sv_motion.Plane_frame.(carried ~from:(of_pose ran) ~onto:(of_pose now))
      (then_.y, then_.x)
  in
  let heading = now.heading +. then_.heading -. ran.heading in
  { x; y; heading = Sv_rules.Goal_route.wrap heading }

(* The player stands where the walk starts until its first sticks. *)
let begun t ~t_ms =
  match Sv_motion.Sent_sticks.began t.sent with
  | Some _ -> t
  | None ->
      let belief = Place_belief.stood t.belief ~until_ms:t_ms in
      { t with belief; tilt_known_ms = Float.max t.tilt_known_ms t_ms }

let sent t (batch : Sv_motion.Sent_sticks.batch) =
  let t = begun t ~t_ms:batch.from_ms in
  { t with sent = Sv_motion.Sent_sticks.add t.sent batch }

let let_go t ~at_ms =
  { t with sent = Sv_motion.Sent_sticks.let_go t.sent ~at_ms }

let held t ~from_ms ~to_ms =
  { t with sent = Sv_motion.Sent_sticks.held t.sent ~from_ms ~to_ms }

let tilted t ~tilt ~from_ms ~to_ms =
  Sv_motion.Motion.tilted t.motion
    (Sv_motion.Sent_sticks.between t.sent ~from_ms ~to_ms)
    { from_ms = 0.; until_ms = Float.infinity }
    ~tilt

let tilt t ~t_ms =
  let { at_ms; tilt } = t.tilt_at in
  if t_ms <= at_ms then tilt
  else tilt +. tilted t ~tilt ~from_ms:at_ms ~to_ms:t_ms

let shown_ms t at_ms = at_ms -. t.delays.picture_lag_ms

let on_screen t ~t_ms =
  let at_ms = shown_ms t t_ms in
  if at_ms <= t.tilt_at.at_ms then t
  else { t with tilt_at = { at_ms; tilt = tilt t ~t_ms:at_ms } }

let battle_over t ~t_ms =
  {
    t with
    tilt_at = { at_ms = t_ms; tilt = level_tilt };
    tilt_known_ms = t_ms;
    tilt_read_from_ms = t_ms;
  }

let tilt_read t ~taken_ms tilt =
  if taken_ms < t.tilt_read_from_ms then t
  else
    {
      t with
      tilt_at = { at_ms = shown_ms t taken_ms; tilt };
      tilt_known_ms = Float.max t.tilt_known_ms taken_ms;
      tilt_read_from_ms = taken_ms;
    }

let turn_read t ~from_ms ~to_ms ~deg =
  let from_ms = shown_ms t from_ms and to_ms = shown_ms t to_ms in
  { t with sent = Sv_motion.Sent_sticks.turned t.sent ~from_ms ~to_ms ~deg }

let look t picture =
  let belief, believed = Place_belief.look (for_belief t) t.belief picture in
  ({ t with belief }, believed)

let take t picture =
  { t with belief = Place_belief.take (for_belief t) t.belief picture }

let due t ~t_ms = Place_belief.due (for_belief t) t.belief ~t_ms
let last_verdict t = Place_belief.last_verdict t.belief

let set_down t ~error ~t_ms pose =
  { t with belief = Place_belief.start ~error ~t_ms pose }

let tilt_known_ms t = t.tilt_known_ms
