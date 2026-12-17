(* Each track is a constant-speed Kalman filter, one per axis (along and
   across the line). A sighting's error is that of the camera: the feet's row
   read a few pixels off puts a far Pokémon much farther off (the range error
   grows with the square of its distance), while its side is good. *)

type axis = { pos : float; vel : float; pp : float; pv : float; vv : float }

type track = {
  along : float;
  across : float;
  hits : int;
  unseen_ms : float;
  moving : float * float;
  sigma : float;
  speed_sigma : float;
  a : axis;
  c : axis;
}

let ms_per_s = 1000.

(* A track is believed after three sightings: a friend or an item is taken
   for a Pokémon in a frame now and then, seldom three times running. *)
let confirm_hits = 3
let confirmed track = track.hits >= confirm_hits

type memory = {
  confirm_within_ms : float;  (** a first sighting not repeated: a stray blob *)
  forget_in_view_ms : float;  (** unseen where the camera shows it *)
  forget_out_of_view_ms : float;  (** unseen beside or behind the player *)
  forget_behind : float;  (** passed by this much *)
  max_speed : float;
}

let memory =
  {
    confirm_within_ms = 300.;
    forget_in_view_ms = 500.;
    forget_out_of_view_ms = 5000.;
    forget_behind = 3.5;
    max_speed = 1.5;
  }

(* The camera's errors. One pixel row of the feet is [range²/px_range] of
   range (focal {!Sv_rules.Camera_focal}, the camera about 1.07 s above the ground); the
   reader's rows are off by about [feet_px], its columns by [side_px]. Range
   is from the camera, [behind] the player. *)
type camera = {
  px_range : float;
  feet_px : float;
  side_px : float;
  focal_px : float;
  behind : float;
  least_side : float;  (** a sighting's side is never better than this *)
}

let camera =
  {
    px_range = 1500.;
    feet_px = 5.;
    side_px = 3.;
    focal_px = Sv_rules.Camera_focal.full_hd_px;
    behind = 1.9;
    least_side = 0.05;
  }

(* How fast a Pokémon's speed may change: a walk starts, stops or turns into a
   charge within about a second. *)
let accel = 2.0

(* A gate in standard deviations, and the nearest a sighting is always that
   track's and the farthest it never is. *)
type gate = { sigmas : float; always : float; never : float }

let gate = { sigmas = 3.; always = 0.4; never = 3. }

(* A new track's speed is unknown, up to a Pokémon's walk. *)
let start_vv = (memory.max_speed /. 2.) ** 2.

(* The variance of a sighting at ([ra], [rc]) from the walk, along and across
   the line. *)
let measured_variance (ra, rc) =
  let z = Float.hypot ra rc +. camera.behind in
  let range = camera.feet_px *. z *. z /. camera.px_range
  and side =
    Float.max camera.least_side (camera.side_px *. z /. camera.focal_px)
  in
  let bearing = Float.atan2 rc (Float.max 0. ra +. camera.behind) in
  let cs = cos bearing and sn = sin bearing in
  let r2 = range *. range and s2 = side *. side in
  ((r2 *. cs *. cs) +. (s2 *. sn *. sn), (r2 *. sn *. sn) +. (s2 *. cs *. cs))

let fresh pos var = { pos; vel = 0.; pp = var; pv = 0.; vv = start_vv }

(* Powers and halves of the constant-speed model's noise. *)
let cube = 3.
let fourth = 4.
let half = 2.

let predict ~dt x =
  let q = accel *. accel in
  {
    pos = x.pos +. (x.vel *. dt);
    vel = x.vel;
    pp =
      x.pp
      +. (dt *. ((half *. x.pv) +. (dt *. x.vv)))
      +. (q *. (dt ** fourth) /. fourth);
    pv = x.pv +. (dt *. x.vv) +. (q *. (dt ** cube) /. half);
    vv = x.vv +. (q *. dt *. dt);
  }

let clamp v = Float.max (-.memory.max_speed) (Float.min memory.max_speed v)

(* A sighting this many of its standard deviations off the prediction means
   the Pokémon changed pace (a standing one starting a charge): its speed is
   opened up again so the next sightings set it at once. *)
let manoeuvre_sigmas = 3.

let update x z var =
  let s0 = x.pp +. var in
  let x =
    if Float.abs (z -. x.pos) > manoeuvre_sigmas *. sqrt s0 then
      { x with vv = Float.max x.vv start_vv; pv = 0. }
    else x
  in
  let s = x.pp +. var in
  let k1 = x.pp /. s and k2 = x.pv /. s and y = z -. x.pos in
  {
    pos = x.pos +. (k1 *. y);
    vel = clamp (x.vel +. (k2 *. y));
    pp = (1. -. k1) *. x.pp;
    pv = (1. -. k1) *. x.pv;
    vv = x.vv -. (k2 *. x.pv);
  }

(* The speed the planner is given: none until it stands out of its own
   uncertainty by [trust_sigmas]. *)
let trust_sigmas = 2.

let finished ~hits ~unseen_ms a c =
  let speed_sigma = sqrt ((a.vv +. c.vv) /. half) in
  let moving =
    if Float.hypot a.vel c.vel > trust_sigmas *. speed_sigma then (a.vel, c.vel)
    else (0., 0.)
  in
  {
    along = a.pos;
    across = c.pos;
    hits;
    unseen_ms;
    moving;
    sigma = sqrt (a.pp +. c.pp);
    speed_sigma;
    a;
    c;
  }

(* A Pokémon coming at the walk is believed sooner than one going its way:
   its speed counts once it stands out by one sigma. *)
let speed ~walk:(gone, off_line) track =
  let va = track.a.vel and vc = track.c.vel in
  let closing =
    ((track.along -. gone) *. va) +. ((track.across -. off_line) *. vc) < 0.
  in
  if closing && Float.hypot va vc > track.speed_sigma then (va, vc)
  else track.moving

let standing ~along ~across ~hits =
  let var = camera.least_side *. camera.least_side in
  let a = { (fresh along var) with vv = 0. }
  and c = { (fresh across var) with vv = 0. } in
  finished ~hits ~unseen_ms:0. a c

(* Half the camera's view across, as a slope, and the nearest it shows ahead,
   with a margin for a Pokémon cut by the frame's side. *)
let view_slope = 0.55
let view_from = 0.8

let in_view (gone, off_line) track =
  let ahead = track.along -. gone and side = track.across -. off_line in
  ahead > view_from && Float.abs side < ahead *. view_slope

let drift ~dt_ms track =
  let dt = dt_ms /. ms_per_s in
  finished ~hits:track.hits ~unseen_ms:(track.unseen_ms +. dt_ms)
    (predict ~dt track.a) (predict ~dt track.c)

let forget_after walk track =
  if not (confirmed track) then memory.confirm_within_ms
  else if in_view walk track then memory.forget_in_view_ms
  else memory.forget_out_of_view_ms

let keep ((gone, _) as walk) track =
  track.along -. gone >= -.memory.forget_behind
  && track.unseen_ms <= forget_after walk track

let moved ~walk ~dt_ms tracks =
  List.filter (keep walk) (List.map (drift ~dt_ms) tracks)

(* How far a sighting is from a track, in its standard deviations; none
   outside the gate. *)
let distance (va, vc) track (along, across) =
  let ya = along -. track.along and yc = across -. track.across in
  let plain = Float.hypot ya yc in
  let d =
    sqrt ((ya *. ya /. (track.a.pp +. va)) +. (yc *. yc /. (track.c.pp +. vc)))
  in
  if plain <= gate.always then Some (Float.min d gate.sigmas)
  else if plain > gate.never || d > gate.sigmas then None
  else Some d

let seen_again track (va, vc) (along, across) =
  finished ~hits:(track.hits + 1) ~unseen_ms:0. (update track.a along va)
    (update track.c across vc)

let nearest var tracks place =
  List.fold_left
    (fun best track ->
      match (distance var track place, best) with
      | Some d, Some (_, b) when d >= b -> best
      | Some d, _ -> Some (track, d)
      | None, _ -> best)
    None tracks

let place ~from:(gone, off_line) (tracks, found) ((along, across) as p) =
  let var = measured_variance (along -. gone, across -. off_line) in
  match nearest var tracks p with
  | Some (track, _) ->
      (List.filter (fun t -> t != track) tracks, seen_again track var p :: found)
  | None ->
      let va, vc = var in
      ( tracks,
        finished ~hits:1 ~unseen_ms:0. (fresh along va) (fresh across vc)
        :: found )

let seen ?(from = (0., 0.)) tracks places =
  let old, found = List.fold_left (place ~from) (tracks, []) places in
  found @ old
