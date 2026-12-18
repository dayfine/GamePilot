module R = Sv_rules.Goal_route

type pose = { x : float; y : float; heading : float }

type straight = {
  hold_ms : int;
  turn_deg : float;
  hazards : Plane_hazards.t;
  goal_side : float;
  stop_gate : Sv_rules.Keyframe_gate.t option;
}

type straight_end =
  | Ran_out of (Recorded_path.point * float) option
  | Fled of { ran_ms : float }
  | Stopped

type game_steps = {
  turn_camera : deg:float -> unit;
  run_straight : straight -> (straight_end, Engine_run.Failure.cause) result;
  fix_place :
    heading_prior:(float * float) option ->
    prior:R.point ->
    radius:float ->
    Landmark_fix.fix option;
  approach : pose -> (unit, Engine_run.Failure.cause) result;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let ( let* ) = Result.bind

(* A battle's push measured 1 to 3 s; the straight's own drift on top. *)
let fled_radius = 5.
let most_battles = 5
let ms_per_s = 1000.
let half_turn = 180.

(* A turn this small is left to the dodge's way back; turns up to
   [running_turn_max_deg] curve on the run (LStick held forward + RStick),
   larger turns (e.g. after a battle) stop to face cleanly. *)
let least_turn_deg = 2.
let running_turn_max_deg = 25.
let fix_min_landmarks = 2
let fix_max_rms_deg = 10.
let two_lm_max_jump_s = 3.0
let two_lm_max_rms_deg = 5.
let point_of (p : pose) = { R.x = p.x; y = p.y }

let ran_along (p : pose) target ~ran_ms =
  let d = R.distance (point_of p) target in
  let s = Float.min d (ran_ms /. ms_per_s) in
  let h = R.bearing (point_of p) target *. Float.pi /. half_turn in
  { p with x = p.x +. (s *. sin h); y = p.y +. (s *. cos h) }

type walk = {
  pose : pose;
  spent_ms : float;
  battles : int;
  doubt : bool;
  goal_runs : int;  (** straights run again at the goal *)
  drift : float;  (** how far off its reckoned place the walk may be *)
}

(* How far off the walk may be: a straight's heading is a few degrees off
   (the plane's scale, the camera's taps: 2 to 10 degrees after four straights
   in the meadow sim), 0.05 s for each second run; a landmark fix, 1 s (the
   meadow sim's median fix error 1.34 s); no fix after a battle, its push. A
   drop's room grows by it, up to [most_drift]: 99.58's route runs 1.8 s from
   the chasm's rim. *)
type drifts = { per_s : float; fixed : float; most_drift : float }

let drifts = { per_s = 0.05; fixed = 1.; most_drift = 1.5 }

(* At the goal a straight that ends more than [within] off it is run again,
   this many times at most: a dodge's detour may end it short. *)
let most_goal_runs = 2
let point_text (p : R.point) = Printf.sprintf "(%.1f, %.1f)" p.x p.y

let not_reached steps (g : R.t) (w : walk) =
  steps.failed "goal_not_reached"
    (Printf.sprintf
       "ran %.1f s, the limit %.1f s, and is at (%.1f, %.1f) believed, %.1f s \
        from the goal %s."
       (w.spent_ms /. ms_per_s)
       (R.time_limit_ms g /. ms_per_s)
       w.pose.x w.pose.y
       (R.distance (point_of w.pose) g.goal)
       (point_text g.goal))

let too_many_battles steps =
  steps.failed "leg_interrupted"
    (Printf.sprintf "%d wild battles cut the goal walk." most_battles)

let usable_fix (f : Landmark_fix.fix) =
  f.landmarks >= fix_min_landmarks && f.rms_deg <= fix_max_rms_deg

(* A 2-landmark bearing fix can slide along its range ambiguity up to the full
   search radius; accept its heading, but only accept a position jump > 2.5 s
   when 3+ landmarks constrain the point. *)
let apply_flee_fix (believed : pose) (f : Landmark_fix.fix) =
  let jump = R.distance (point_of believed) { x = f.x; y = f.y } in
  if
    f.landmarks >= 3
    || (f.rms_deg <= two_lm_max_rms_deg && jump <= two_lm_max_jump_s)
  then ({ x = f.x; y = f.y; heading = f.heading }, drifts.fixed)
  else ({ believed with heading = f.heading }, drifts.most_drift)

(* A fled battle: as far along as it ran, then fixed from the landmarks. *)
let after_flee steps (w : walk) target ~ran_ms =
  let believed = ran_along w.pose target ~ran_ms in
  let pose =
    match
      steps.fix_place ~heading_prior:None ~prior:(point_of believed)
        ~radius:fled_radius
    with
    | Some f when usable_fix f -> apply_flee_fix believed f
    | Some f when f.landmarks = 1 ->
        steps.log
          (Printf.sprintf
             "goal walk: post-battle heading fix from 1 landmark, heading %.0f \
              deg."
             f.heading);
        ({ believed with heading = f.heading }, drifts.most_drift)
    | Some f ->
        steps.log
          (Printf.sprintf
             "goal walk: ignored unreliable post-battle fix (%d landmarks, \
              %.1f deg rms)."
             f.landmarks f.rms_deg);
        (believed, w.drift +. fled_radius)
    | None ->
        steps.log
          "goal walk: no landmark fix; going on from where the sticks put us.";
        (believed, w.drift +. fled_radius)
  in
  let pose, drift = pose in
  {
    w with
    pose;
    spent_ms = w.spent_ms +. ran_ms;
    battles = w.battles + 1;
    doubt = true;
    drift;
  }

(* Face [target]: large turns and the very first turn from standstill stop and
   turn standing (a curved turn from standstill loses ~6 deg of yaw); normal
   mid-walk waypoint bends stay moving and pass [turn_deg] into the leg's
   curved start. *)
let face steps (w : walk) target =
  let want = R.bearing (point_of w.pose) target in
  let turn = R.wrap (want -. w.pose.heading) in
  if Float.abs turn < least_turn_deg then
    ({ w with pose = { w.pose with heading = want } }, 0., want)
  else if w.spent_ms > 0. && Float.abs turn <= running_turn_max_deg then
    (w, turn, want)
  else (
    steps.turn_camera ~deg:turn;
    ({ w with pose = { w.pose with heading = want } }, 0., want))

(* Where the way turns at a point: a turn this small is no side. *)
let side_deg = 10.

let goal_side ~heading target = function
  | next :: _ ->
      let turn = R.wrap (R.bearing target next -. heading) in
      if turn >= side_deg then 1. else if turn <= -.side_deg then -1. else 0.
  | [] -> 0.

let course (g : R.t) (w : walk) ~turn_deg ~want_heading target rest ~hold_ms =
  let added = drifts.per_s *. float_of_int hold_ms /. ms_per_s in
  let slack = Float.min drifts.most_drift (w.drift +. added) in
  let hazards =
    Plane_hazards.in_frame ~slack g.hazards ~from:(point_of w.pose)
      ~heading:w.pose.heading
  in
  let stop_gate =
    if List.length rest <= 1 then
      Option.map (fun (a : R.approach) -> a.gate) g.approach
    else None
  in
  {
    hold_ms;
    turn_deg;
    hazards;
    goal_side = goal_side ~heading:want_heading target rest;
    stop_gate;
  }

(* A straight's reckoned end, from its own frame (along its starting heading,
   to its right) to the plane, with heading updated by its actual camera yaw
   delta so right-stick dodge turns carry cleanly into the next leg. *)
let ended_at (p : pose) ~want_heading (target : R.point) = function
  | None -> { x = target.x; y = target.y; heading = want_heading }
  | Some ((along, across), yaw_delta) ->
      let h = p.heading *. Float.pi /. half_turn in
      {
        x = p.x +. (along *. sin h) +. (across *. cos h);
        y = p.y +. (along *. cos h) -. (across *. sin h);
        heading = R.wrap (p.heading +. yaw_delta);
      }

(* A fix after a flee may be off by a second or more along the far
   landmarks' range: at the goal the near ones place the walk again. *)
let recheck_radius = 3.

(* Heading spread accumulated over a battle-free walk before recheck. *)
let recheck_heading_sd = 8.

(* Mid-route 3-look forward recheck after ~25 s of running without a fix so
   long routes (e.g. Station 1 -> Station 2) re-centre before narrow gaps
   where 3+ landmarks are in clear view. Skip scanning when fewer than 2
   landmarks lie ahead within visual range so the walk never pauses pointlessly
   where no landmarks can match. *)
let mid_recheck_drift = 1.15
let mid_recheck_min_landmarks = 3
let mid_recheck_max_rms_deg = 4.5
let mid_recheck_two_lm_max_rms_deg = 3.0
let mid_recheck_two_lm_max_jump_s = 2.5
let mid_recheck_strong_max_jump_s = 4.0
let mid_recheck_max_heading_jump_deg = 15.

(* A single landmark seen in two or more looks fixes only the heading (from the
   reckoned point); late on long walks, e.g. the Station 2 huts on the last
   legs, it is often the only landmark in view. Past this jump it is likelier a
   false match than drift. *)
let one_landmark_max_heading_jump_deg = 30.
let strong_fix_max_rms_deg = 3.5
let landmark_min_range = 2.5
let landmark_max_range = 65.
let landmark_cone_deg = 85.

let landmarks_ahead (g : R.t) (p : pose) =
  let at = point_of p in
  List.length
    (List.filter
       (fun (l : R.landmark) ->
         let d = R.distance at l.at in
         let rel = Float.abs (R.wrap (R.bearing at l.at -. p.heading)) in
         d >= landmark_min_range && d <= landmark_max_range
         && rel <= landmark_cone_deg)
       g.landmarks)

let accept_recheck (w : walk) rest (f : Landmark_fix.fix) =
  let heading_jump = Float.abs (R.wrap (f.heading -. w.pose.heading)) in
  let pos_jump = R.distance (point_of w.pose) { x = f.x; y = f.y } in
  let strong_fix =
    f.landmarks >= mid_recheck_min_landmarks
    && f.rms_deg <= strong_fix_max_rms_deg
  in
  let heading_ok =
    w.battles > 0 || strong_fix
    || heading_jump <= mid_recheck_max_heading_jump_deg
  in
  let quality_ok =
    usable_fix f && heading_ok
    && ((rest = [] && (w.battles > 0 || f.rms_deg <= mid_recheck_max_rms_deg))
       || f.landmarks >= mid_recheck_min_landmarks
          && f.rms_deg <= mid_recheck_max_rms_deg
       || f.landmarks >= fix_min_landmarks
          && f.rms_deg <= mid_recheck_two_lm_max_rms_deg
          && pos_jump <= mid_recheck_two_lm_max_jump_s)
  in
  if not quality_ok then
    if
      f.landmarks = 1
      && (w.battles > 0 || heading_jump <= one_landmark_max_heading_jump_deg)
    then `Heading_only
    else `Reject
  else if w.battles = 0 then
    let max_full_jump =
      if strong_fix then mid_recheck_strong_max_jump_s
      else mid_recheck_two_lm_max_jump_s
    in
    if pos_jump > max_full_jump then `Heading_only else `Full
  else `Full

let after_ran_out steps w ~want_heading target ~hold_ms at =
  let pose = ended_at w.pose ~want_heading target at in
  let away = R.distance (point_of pose) target in
  steps.log
    (Printf.sprintf
       "goal walk: the straight ended at %s reckoned, %.1f s from %s."
       (point_text (point_of pose))
       away (point_text target));
  let ran_s = float_of_int hold_ms /. ms_per_s in
  {
    w with
    pose;
    spent_ms = w.spent_ms +. float_of_int hold_ms;
    drift = w.drift +. (drifts.per_s *. ran_s);
  }

let sharp_turn_deg = 45.

let is_sharp_turn (w : walk) target =
  Float.abs (R.wrap (R.bearing (point_of w.pose) target -. w.pose.heading))
  >= sharp_turn_deg

let rec walk_to steps (g : R.t) (w : walk) = function
  | [ target ] when w.doubt && w.spent_ms > 0. && g.landmarks <> [] ->
      let w =
        if is_sharp_turn w target then
          let w, _, _ = face steps w target in
          w
        else w
      in
      recheck steps g { w with doubt = false } target []
  | target :: (_ :: _ as rest)
    when w.drift >= mid_recheck_drift
         && landmarks_ahead g w.pose >= mid_recheck_min_landmarks ->
      recheck steps g { w with drift = 0. } target rest
  | target :: (_ :: _ as rest)
    when w.drift >= mid_recheck_drift && is_sharp_turn w target ->
      let corner = point_of w.pose in
      let w, _, _ = face steps w target in
      if landmarks_ahead g w.pose >= fix_min_landmarks then
        let w = { w with drift = 0. } in
        recheck steps g w corner (target :: rest)
      else walk_to steps g { w with drift = 0. } (target :: rest)
  | [] -> Ok w
  | target :: rest ->
      let d = R.distance (point_of w.pose) target in
      if d <= g.within then walk_to steps g w rest
      else if w.spent_ms > R.time_limit_ms g then Error (not_reached steps g w)
      else
        let w, turn_deg, want_heading = face steps w target in
        straight steps g w ~turn_deg ~want_heading target rest ~d

and straight steps g w ~turn_deg ~want_heading target rest ~d =
  steps.log
    (Printf.sprintf
       "goal walk: from (%.1f, %.1f) to %s, %.1f s at heading %.0f deg."
       w.pose.x w.pose.y (point_text target) d want_heading);
  let hold_ms = int_of_float (d *. ms_per_s) in
  let* ended =
    steps.run_straight (course g w ~turn_deg ~want_heading target rest ~hold_ms)
  in
  match ended with
  | Ran_out at ->
      let w = after_ran_out steps w ~want_heading target ~hold_ms at in
      if rest <> [] then walk_to steps g w rest
      else if w.goal_runs < most_goal_runs then
        walk_to steps g { w with goal_runs = w.goal_runs + 1 } [ target ]
      else walk_to steps g w []
  | Stopped -> Ok { w with pose = { w.pose with heading = want_heading } }
  | Fled _ when w.battles + 1 >= most_battles -> Error (too_many_battles steps)
  | Fled { ran_ms } ->
      let w = after_flee steps w target ~ran_ms in
      let w = if rest = [] then { w with doubt = false } else w in
      walk_to steps g w (target :: rest)

and recheck steps g w target rest =
  let heading_prior =
    if
      rest <> []
      || (w.battles = 0 && landmarks_ahead g w.pose >= fix_min_landmarks)
    then Some (w.pose.heading, recheck_heading_sd)
    else None
  in
  let label = if rest = [] then "before final leg" else "mid-route" in
  match
    steps.fix_place ~heading_prior ~prior:(point_of w.pose)
      ~radius:recheck_radius
  with
  | Some f -> (
      match accept_recheck w rest f with
      | `Full ->
          let pose = { x = f.x; y = f.y; heading = f.heading } in
          steps.log
            (Printf.sprintf "goal walk: checked %s, (%.1f, %.1f)." label f.x f.y);
          walk_to steps g { w with pose; drift = 0. } (target :: rest)
      | `Heading_only ->
          let pose = { w.pose with heading = f.heading } in
          steps.log
            (Printf.sprintf "goal walk: checked %s heading %.0f deg." label
               f.heading);
          walk_to steps g { w with pose; drift = 0. } (target :: rest)
      | `Reject ->
          steps.log
            (Printf.sprintf
               "goal walk: ignored weak %s fix (%d landmarks, %.1f deg rms); \
                keeping reckoned pose."
               label f.landmarks f.rms_deg);
          walk_to steps g w (target :: rest))
  | None -> walk_to steps g w (target :: rest)

(* Every walk checks its place before the final leg, battle or not: over a long
   dodging walk heading errors accumulate 1.5 to 3 s of drift, which a quick
   forward-cone landmark check corrects before the final approach. *)
let run steps (g : R.t) =
  let start =
    {
      pose = { x = g.from.x; y = g.from.y; heading = g.from_heading };
      spent_ms = 0.;
      battles = 0;
      doubt = true;
      goal_runs = 0;
      drift = 0.;
    }
  in
  let* w = walk_to steps g start (g.via @ [ g.goal ]) in
  steps.log
    (Printf.sprintf
       "goal walk: at the goal as reckoned, (%.1f, %.1f), %.1f s running, %d \
        battle(s)."
       w.pose.x w.pose.y (w.spent_ms /. ms_per_s) w.battles);
  let* () = steps.approach w.pose in
  Ok w.pose
