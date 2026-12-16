module R = Sv_rules.Goal_route

type bearing = { at : R.point; deg : float; sd : float }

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

(* The coarse grid's step and the fine grid's, seconds of running. *)
let coarse = 0.25
let fine = 0.05

(* The heading that best lines the bearings up from [p]: their offsets'
   weighted circular mean. *)
let offset p bs =
  let s, c =
    List.fold_left
      (fun (s, c) b ->
        let w = 1. /. (b.sd *. b.sd) in
        let o = radians (R.bearing p b.at -. b.deg) in
        (s +. (w *. sin o), c +. (w *. cos o)))
      (0., 0.) bs
  in
  degrees (Float.atan2 s c)

let residuals p bs heading =
  List.map (fun b -> (R.wrap (R.bearing p b.at -. b.deg -. heading), b.sd)) bs

let cost ~prior ~spread p bs =
  let heading = offset p bs in
  let fit =
    List.fold_left
      (fun acc (r, sd) -> acc +. ((r /. sd) ** 2.))
      0. (residuals p bs heading)
  in
  (fit +. ((R.distance p prior /. spread) ** 2.), heading)

let best ~prior ~spread ~centre ~half ~step bs =
  let n = int_of_float (Float.round (half /. step)) in
  let pick ((c0, _, _) as acc) i j =
    let p =
      {
        R.x = centre.R.x +. (float_of_int i *. step);
        y = centre.y +. (float_of_int j *. step);
      }
    in
    let c, h = cost ~prior ~spread p bs in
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

let solve ~prior ~radius bs =
  if distinct bs < 2 then None
  else
    let spread = Float.max fine radius in
    let _, p, _ =
      best ~prior ~spread ~centre:prior ~half:(2. *. radius) ~step:coarse bs
    in
    let _, p, heading =
      best ~prior ~spread ~centre:p ~half:coarse ~step:fine bs
    in
    let rs = residuals p bs heading in
    let rms =
      sqrt
        (List.fold_left (fun a (r, _) -> a +. (r *. r)) 0. rs
        /. float_of_int (List.length rs))
    in
    Some
      {
        x = p.x;
        y = p.y;
        heading = R.wrap heading;
        rms_deg = rms;
        landmarks = distinct bs;
      }

type game_steps = {
  turn : deg:float -> unit;
  read : unit -> (R.landmark * float) list;
  log : string -> unit;
}

let step_deg = 45.
let steps_round = 8

(* A read bearing's own spread: the picture's fit, a few pixels of 1920. *)
let bearing_sd = 1.5

(* The landmark's own place's spread seen from the prior, in degrees. *)
let sd_from ~prior (l : R.landmark) =
  let range = Float.max 1. (R.distance prior l.at) in
  Float.hypot bearing_sd (degrees (Float.atan2 l.error range))

let seen ~prior ~turned (l, deg) =
  { at = l.R.at; deg = turned +. deg; sd = sd_from ~prior l }

let look_round steps ~prior ~radius =
  let rec go i acc =
    let turned = float_of_int i *. step_deg in
    let acc = acc @ List.map (seen ~prior ~turned) (steps.read ()) in
    steps.turn ~deg:step_deg;
    if i + 1 >= steps_round then acc else go (i + 1) acc
  in
  let bs = go 0 [] in
  let fix = solve ~prior ~radius bs in
  steps.log
    (match fix with
    | Some f ->
        Printf.sprintf
          "landmark fix: %d bearings of %d landmarks place us at (%.1f, %.1f) \
           heading %.0f deg, %.1f deg rms."
          (List.length bs) f.landmarks f.x f.y f.heading f.rms_deg
    | None ->
        Printf.sprintf
          "landmark fix: %d bearings, fewer than 2 landmarks; the place stays \
           in doubt."
          (List.length bs));
  fix
