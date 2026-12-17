module G = Meadow_geometry

type sample = { at : G.vec; dt_ms : float }

type t = {
  total_s : float;
  jitter_deg_per_s : float;
  direction_reversals : int;
  pause_ms : float;
  pause_ratio : float;
  pauses : int;
  path_length : float;
  net_distance : float;
  effective_speed : float;
  detour_ratio : float;
}

type human_baseline = {
  total_s : float;
  reversals : float;
  pause_s : float;
  jitter_deg_per_s : float;
}

type xtm = {
  time_xtm : float;
  turns_xtm : float;
  pause_xtm : float;
  jitter_xtm : float;
}

let ms_per_s = 1000.
let half_turn = 180.
let full_turn = 360.
let min_moving_speed = 0.1
let min_pause_ms = 100.
let reversal_deg = 10.
let min_net_distance = 1e-3

let wrap_deg d =
  let r = Float.rem d full_turn in
  if r > half_turn then r -. full_turn
  else if r < -.half_turn then r +. full_turn
  else r

let heading_deg dx dy = Float.atan2 dx dy *. half_turn /. Float.pi

type acc = {
  prev : G.vec;
  total_ms : float;
  moving_ms : float;
  pause_ms : float;
  cur_pause_ms : float;
  pauses : int;
  path_length : float;
  prev_heading : float option;
  turn_deg : float;
  turn_sign : int;
  pending_turn : float;
  reversals : int;
}

let flush_pause a =
  let pauses =
    if a.cur_pause_ms >= min_pause_ms then a.pauses + 1 else a.pauses
  in
  { a with cur_pause_ms = 0.; pauses }

let accumulate_reversal a sign delta =
  let pending = a.pending_turn +. delta in
  if Float.abs pending >= reversal_deg then
    { a with turn_sign = sign; pending_turn = 0.; reversals = a.reversals + 1 }
  else { a with pending_turn = pending }

let init_turn_sign a delta =
  let pending = a.pending_turn +. delta in
  if Float.abs pending >= reversal_deg then
    { a with turn_sign = (if pending > 0. then 1 else -1); pending_turn = 0. }
  else { a with pending_turn = pending }

let step_reversal a delta =
  let sign = if delta > 0. then 1 else if delta < 0. then -1 else 0 in
  if sign = 0 then a
  else if a.turn_sign = 0 then init_turn_sign a delta
  else if sign = a.turn_sign then { a with pending_turn = 0. }
  else accumulate_reversal a sign delta

let step_heading a h =
  match a.prev_heading with
  | None -> { a with prev_heading = Some h }
  | Some prev_h ->
      let delta = wrap_deg (h -. prev_h) in
      let a = step_reversal a delta in
      { a with prev_heading = Some h; turn_deg = a.turn_deg +. Float.abs delta }

let step_sample a (s : sample) =
  let dx = s.at.x -. a.prev.x and dy = s.at.y -. a.prev.y in
  let dist = Float.hypot dx dy in
  let dt_s = s.dt_ms /. ms_per_s in
  let a = { a with prev = s.at; total_ms = a.total_ms +. s.dt_ms } in
  if dt_s > 0. && dist >= min_moving_speed *. dt_s then
    let a = flush_pause a in
    let h = heading_deg dx dy in
    let a = step_heading a h in
    {
      a with
      moving_ms = a.moving_ms +. s.dt_ms;
      path_length = a.path_length +. dist;
    }
  else
    {
      a with
      pause_ms = a.pause_ms +. s.dt_ms;
      cur_pause_ms = a.cur_pause_ms +. s.dt_ms;
    }

let empty_acc start =
  {
    prev = start;
    total_ms = 0.;
    moving_ms = 0.;
    pause_ms = 0.;
    cur_pause_ms = 0.;
    pauses = 0;
    path_length = 0.;
    prev_heading = None;
    turn_deg = 0.;
    turn_sign = 0;
    pending_turn = 0.;
    reversals = 0;
  }

let of_samples ~start samples =
  let a = flush_pause (List.fold_left step_sample (empty_acc start) samples) in
  let net_distance = G.distance start a.prev in
  let total_s = a.total_ms /. ms_per_s in
  let moving_s = a.moving_ms /. ms_per_s in
  let jitter_deg_per_s = if moving_s > 0. then a.turn_deg /. moving_s else 0. in
  let pause_ratio = if a.total_ms > 0. then a.pause_ms /. a.total_ms else 0. in
  let effective_speed = if total_s > 0. then net_distance /. total_s else 0. in
  let detour_ratio =
    if net_distance >= min_net_distance then a.path_length /. net_distance
    else 1.
  in
  {
    total_s;
    jitter_deg_per_s;
    direction_reversals = a.reversals;
    pause_ms = a.pause_ms;
    pause_ratio;
    pauses = a.pauses;
    path_length = a.path_length;
    net_distance;
    effective_speed;
    detour_ratio;
  }

let ratio num den = if den > 0. then num /. den else 0.

let xtm ~baseline (m : t) =
  {
    time_xtm = ratio m.total_s baseline.total_s;
    turns_xtm = ratio (float_of_int m.direction_reversals) baseline.reversals;
    pause_xtm = ratio (m.pause_ms /. ms_per_s) baseline.pause_s;
    jitter_xtm = ratio m.jitter_deg_per_s baseline.jitter_deg_per_s;
  }

let mean f xs =
  match xs with
  | [] -> 0.
  | _ ->
      List.fold_left (fun s x -> s +. f x) 0. xs
      /. float_of_int (List.length xs)

let median f xs =
  match List.sort Float.compare (List.map f xs) with
  | [] -> 0.
  | ys -> List.nth ys (List.length ys / 2)

let pct = 100.

let summary_text (xs : t list) =
  Printf.sprintf
    "jitter %.1f deg/s (rev %.1f/run), pause %.1f s (%.0f%%, %.1f stops), \
     eff_speed %.2fx (detour %.2fx)"
    (median (fun (m : t) -> m.jitter_deg_per_s) xs)
    (mean (fun (m : t) -> float_of_int m.direction_reversals) xs)
    (median (fun (m : t) -> m.pause_ms /. ms_per_s) xs)
    (median (fun (m : t) -> m.pause_ratio *. pct) xs)
    (mean (fun (m : t) -> float_of_int m.pauses) xs)
    (median (fun (m : t) -> m.effective_speed) xs)
    (median (fun (m : t) -> m.detour_ratio) xs)

let xtm_summary_text ~baseline (xs : t list) =
  let rs = List.map (xtm ~baseline) xs in
  Printf.sprintf
    "XTM vs human: time %.2fx, turns %.2fx, pause %.2fx, jitter %.2fx"
    (median (fun r -> r.time_xtm) rs)
    (mean (fun r -> r.turns_xtm) rs)
    (median (fun r -> r.pause_xtm) rs)
    (median (fun r -> r.jitter_xtm) rs)
