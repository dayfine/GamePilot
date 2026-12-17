module R = Sv_rules.Goal_route

type bearing = {
  at : R.point;
  deg : float;
  sd : float;
  range : (float * float) option;
}

type sighting = {
  landmark : R.landmark;
  bearing_deg : float;
  range_s : float option;
}

type fix = {
  x : float;
  y : float;
  heading : float;
  rms_deg : float;
  landmarks : int;
}

let half_turn = 180.
let radians d = d *. Float.pi /. half_turn
let degrees r = r *. half_turn /. Float.pi

(* Coarse/fine grid steps (s) and Cauchy robust scale (z-score). *)
let coarse = 0.25
let fine = 0.05
let robust_z = 3.5
let robust_z2 = robust_z *. robust_z
let robust_loss z = z *. z /. (1. +. (z *. z /. robust_z2))
let robust_weight z = 1. /. (1. +. (z *. z /. robust_z2))

let add_angle (s, c) w deg =
  let o = radians deg in
  (s +. (w *. sin o), c +. (w *. cos o))

let weighted_offset ?heading_prior p bs ~weight_of =
  let acc =
    List.fold_left
      (fun acc b ->
        let o = R.bearing p b.at -. b.deg in
        add_angle acc (weight_of b o) o)
      (0., 0.) bs
  in
  let s, c =
    match heading_prior with
    | Some (hp, hsd) -> add_angle acc (1. /. (hsd *. hsd)) hp
    | None -> acc
  in
  degrees (Float.atan2 s c)

let heading_cost heading = function
  | Some (hp, hsd) -> (R.wrap (heading -. hp) /. hsd) ** 2.
  | None -> 0.

let heading_loss ?heading_prior p bs h =
  let add acc b =
    let r = R.wrap (R.bearing p b.at -. b.deg -. h) in
    acc +. robust_loss (r /. b.sd)
  in
  List.fold_left add 0. bs +. heading_cost h heading_prior

let best_heading ?heading_prior p bs = function
  | [] -> 0.
  | first :: rest ->
      let loss = heading_loss ?heading_prior p bs in
      let pick (bh, bc) h =
        let c = loss h in
        if c < bc then (h, c) else (bh, bc)
      in
      fst (List.fold_left pick (first, loss first) rest)

(* Exact medoid over each observation's implied heading (and optional prior),
   followed by one IRLS circular mean step so false SIFT matches cannot pull
   the heading estimate. *)
let offset ?heading_prior p bs =
  let cands = List.map (fun b -> R.bearing p b.at -. b.deg) bs in
  let cands =
    match heading_prior with Some (hp, _) -> hp :: cands | None -> cands
  in
  let h0 = best_heading ?heading_prior p bs cands in
  let weight_of b o =
    let z = R.wrap (o -. h0) /. b.sd in
    robust_weight z /. (b.sd *. b.sd)
  in
  weighted_offset ?heading_prior p bs ~weight_of

let rms_deg p heading bs =
  let add a b =
    let r = R.wrap (R.bearing p b.at -. b.deg -. heading) in
    a +. (r *. r)
  in
  sqrt (List.fold_left add 0. bs /. float_of_int (List.length bs))

(* Gate each observation's range contribution by its bearing consistency so a
   false SIFT match's random scale never pulls the position estimate. *)
let obs_cost p heading bs =
  let add acc b =
    let zb = R.wrap (R.bearing p b.at -. b.deg -. heading) /. b.sd in
    let r_loss =
      match b.range with
      | Some (rm, rsd) ->
          robust_weight zb *. robust_loss ((R.distance p b.at -. rm) /. rsd)
      | None -> 0.
    in
    acc +. robust_loss zb +. r_loss
  in
  List.fold_left add 0. bs

let cost ?heading_prior ~prior ~spread p bs =
  let heading = offset ?heading_prior p bs in
  let fit_o = obs_cost p heading bs in
  let fit_h = heading_cost heading heading_prior in
  (fit_o +. fit_h +. ((R.distance p prior /. spread) ** 2.), heading)

let best ?heading_prior ~prior ~spread ~centre ~half ~step bs =
  let n = int_of_float (Float.round (half /. step)) in
  let pick ((c0, _, _) as acc) i j =
    let x = centre.R.x +. (float_of_int i *. step)
    and y = centre.R.y +. (float_of_int j *. step) in
    let p = { R.x; y } in
    let c, h = cost ?heading_prior ~prior ~spread p bs in
    if c < c0 then (c, p, h) else acc
  in
  let rec rows acc i =
    if i > n then acc
    else
      let rec cols acc j = if j > n then acc else cols (pick acc i j) (j + 1) in
      rows (cols acc (-n)) (i + 1)
  in
  rows (Float.infinity, centre, 0.) (-n)

let distinct bs =
  List.length (List.sort_uniq compare (List.map (fun b -> (b.at.x, b.at.y)) bs))

let inliers_of p heading bs =
  List.filter
    (fun b ->
      Float.abs (R.wrap (R.bearing p b.at -. b.deg -. heading))
      <= robust_z *. b.sd)
    bs

let fit_grid ?heading_prior ~prior ~spread ~radius bs =
  let _, p, _ =
    best ?heading_prior ~prior ~spread ~centre:prior ~half:(2. *. radius)
      ~step:coarse bs
  in
  best ?heading_prior ~prior ~spread ~centre:p ~half:coarse ~step:fine bs

let max_rms_deg = 25.

let build_fix ~used p heading =
  let rms = rms_deg p heading used in
  if rms > max_rms_deg then None
  else
    let heading = R.wrap heading and landmarks = distinct used in
    Some { x = p.x; y = p.y; heading; rms_deg = rms; landmarks }

let solve ?heading_prior ~prior ~radius bs =
  if distinct bs < 2 then None
  else
    let spread = Float.max fine (0.5 *. radius) in
    let _, p0, h0 = fit_grid ?heading_prior ~prior ~spread ~radius bs in
    let clean = inliers_of p0 h0 bs in
    let used = if distinct clean >= 2 then clean else bs in
    let _, p, heading =
      if List.length used < List.length bs then
        fit_grid ?heading_prior ~prior ~spread ~radius used
      else (0., p0, h0)
    in
    build_fix ~used p heading

type game_steps = {
  turn : deg:float -> unit;
  read : unit -> sighting list;
  log : string -> unit;
}

(* Look-round step and noise scales: bearing spread (deg), default scale-range
   sigma (s), and plane [error] half-width divisor. When [heading_prior] is
   known, scan only the front 60 deg cone (-30, 0, +30) instead of 360 deg. *)
let step_deg = 30.
let steps_round = 12
let front_cone_steps = 1

let front_cone =
  0.
  :: (List.init front_cone_steps (fun i -> -.float_of_int (i + 1) *. step_deg)
     @ List.init front_cone_steps (fun i -> float_of_int (i + 1) *. step_deg))

let full_circle = List.init steps_round (fun i -> float_of_int i *. step_deg)
let turn_eps_deg = 0.5
let bearing_sd = 1.5
let default_range_sd = 3.
let error_sigma_div = 2.0
let cluster_deg = 15.

let group_by_id readings =
  let add acc (turned, (s : sighting)) =
    let id = s.landmark.R.id in
    let prev = Option.value (List.assoc_opt id acc) ~default:[] in
    (id, (turned, s) :: prev) :: List.remove_assoc id acc
  in
  List.fold_left add [] readings

(* Cluster readings of one landmark within [cluster_deg] so a single false
   SIFT match never merges with a true reading. *)
let rec add_to_clusters d item acc = function
  | [] -> List.rev ([ item ] :: acc)
  | ((ct, cs) :: _ as c) :: rest
    when Float.abs (R.wrap (d -. R.wrap (ct +. cs.bearing_deg))) <= cluster_deg
    ->
      List.rev_append acc ((item :: c) :: rest)
  | c :: rest -> add_to_clusters d item (c :: acc) rest

let cluster_readings readings =
  List.fold_left
    (fun cs ((t, s) as item) ->
      add_to_clusters (R.wrap (t +. s.bearing_deg)) item [] cs)
    [] readings

let range_of_cluster (l : R.landmark) pos_sd kept =
  match List.filter_map (fun (_, s) -> s.range_s) kept with
  | [] -> None
  | rs ->
      let sorted = Array.of_list (List.sort Float.compare rs) in
      let base = Option.value l.range_sd ~default:default_range_sd in
      let k = sqrt (float_of_int (List.length rs)) in
      Some (sorted.(Array.length sorted / 2), Float.hypot (base /. k) pos_sd)

let summarize_cluster ~prior kept =
  let l = (snd (List.hd kept)).landmark in
  let k = float_of_int (List.length kept) in
  let s, c =
    List.fold_left
      (fun a (t, r) -> add_angle a 1. (t +. r.bearing_deg))
      (0., 0.) kept
  in
  let deg = degrees (Float.atan2 s c) in
  let pos_sd = l.error /. error_sigma_div in
  let dist = Float.max 1. (R.distance prior l.at) in
  let sd =
    Float.hypot (bearing_sd /. sqrt k) (degrees (Float.atan2 pos_sd dist))
  in
  { at = l.R.at; deg; sd; range = range_of_cluster l pos_sd kept }

let heading_only ~prior clusters =
  let longer a c = if List.length c > List.length a then c else a in
  let best = List.fold_left longer [] clusters in
  if List.length best < 2 then None
  else
    let b = summarize_cluster ~prior best in
    let heading = R.wrap (R.bearing prior b.at -. b.deg) in
    Some { x = prior.x; y = prior.y; heading; rms_deg = 0.; landmarks = 1 }

let fmt_found raw f =
  Printf.sprintf
    "landmark fix: %d bearings of %d landmarks place us at (%.1f, %.1f) \
     heading %.0f deg, %.1f deg rms."
    raw f.landmarks f.x f.y f.heading f.rms_deg

let fmt_none raw =
  Printf.sprintf
    "landmark fix: %d bearings, not enough landmarks; the place stays in doubt."
    raw

let scan_angles steps angles =
  let rec go at acc = function
    | [] ->
        let back = R.wrap (-.at) in
        if Float.abs back > turn_eps_deg then steps.turn ~deg:back;
        acc
    | target :: rest ->
        let delta = target -. at in
        if Float.abs delta > turn_eps_deg then steps.turn ~deg:delta;
        go target (acc @ List.map (fun s -> (target, s)) (steps.read ())) rest
  in
  go 0. [] angles

let look_round ?heading_prior steps ~prior ~radius =
  let raw =
    scan_angles steps
      (if Option.is_some heading_prior then front_cone else full_circle)
  in
  let cs =
    List.concat_map (fun (_, r) -> cluster_readings r) (group_by_id raw)
  in
  let bs = List.map (summarize_cluster ~prior) cs in
  let fix =
    match solve ?heading_prior ~prior ~radius bs with
    | Some _ as f -> f
    | None when Option.is_none heading_prior -> heading_only ~prior cs
    | None -> None
  in
  let n = List.length raw in
  steps.log (Option.fold ~none:(fmt_none n) ~some:(fmt_found n) fix);
  fix
