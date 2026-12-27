(* Each track is a constant-speed Kalman filter, one per axis (along the
   camera's view at the last look, and across it). A sighting's error is that of
   the camera: the feet's row read a few pixels off puts a far Pokémon much
   farther off (the range error grows with the square of its distance), while its
   side is good. *)

module Frame = Sv_motion.Plane_frame
module Time_duration = Units.Time_duration

type axis = Axis_filter.t = {
  pos : float;
  vel : float;
  pp : float;
  pv : float;
  vv : float;
}

type track = {
  along : float;
  across : float;
  hits : int;
  unseen_for : Time_duration.t;
  unsure_for : Time_duration.t;
  seen_for : Time_duration.t;
  sigma : float;
  speed_sigma : float;
  axes : float;
  a : axis;
  c : axis;
  last_at : float * float;
  sure : bool;
}

let no_time = Time_duration.of_ms 0.

(* A track is believed after three sightings: a friend or an item is taken
   for a Pokémon in a frame now and then, seldom three times running. *)
let confirm_hits = 3

(* Passed by this much, a track is forgotten. *)
let forget_behind = 3.5

type scale = Track_scale.t

let fixed = Track_scale.fixed
let by_tilt = Track_scale.by_tilt

let confirmed ?(scale = fixed) track =
  track.sure
  || track.hits >= confirm_hits
     && track.seen_for >= Time_duration.of_ms scale.confirm_over_ms

(* A gate in standard deviations, and the nearest a sighting is always that
   track's. *)
type gate = { sigmas : float; always : float }

let gate = { sigmas = 3.; always = 0.4 }

(* Where filters along this heading have it, on the plane. *)
let on_plane axes a c = Frame.along_axes (-.axes) (a.pos, c.pos)

let finished ?(sure = false) ~axes ~hits ~unseen_for ~seen_for a c =
  let speed_sigma = sqrt ((a.vv +. c.vv) /. 2.) in
  let ((along, across) as last_at) = on_plane axes a c in
  {
    along;
    across;
    hits;
    unseen_for;
    unsure_for = no_time;
    seen_for;
    sigma = sqrt (a.pp +. c.pp);
    speed_sigma;
    axes;
    a;
    c;
    last_at;
    sure;
  }

(* A Pokémon coming at the walk is believed sooner than one going its way:
   its speed counts once it stands out by [closing_sigmas], another's by [other_sigmas]. *)
let speed ?(scale = fixed) ?(pace = (0., 0.)) ~walk:(x, y) track =
  let va, vc = Frame.along_axes (-.track.axes) (track.a.vel, track.c.vel) in
  let closing =
    ((track.along -. x) *. va) +. ((track.across -. y) *. vc) < 0.
  in
  let sigmas = if closing then scale.closing_sigmas else scale.other_sigmas in
  if
    track.seen_for >= Time_duration.of_ms scale.speed_after_ms
    && Player_pace.beyond pace (va, vc) > sigmas *. track.speed_sigma
  then (va, vc)
  else (0., 0.)

let standing ~along ~across ~hits =
  let side = Track_scale.fixed.camera.least_side in
  let var = side *. side in
  let a = { (Axis_filter.fresh along var) with vv = 0. }
  and c = { (Axis_filter.fresh across var) with vv = 0. } in
  finished ~axes:0. ~hits ~unseen_for:no_time
    ~seen_for:(Time_duration.of_ms Float.infinity)
    a c

let in_view (view : Track_scale.view) (ahead, side) =
  ahead > view.from && Float.abs side < (ahead +. view.slope_from) *. view.slope

let drift ~dt track =
  let dt_s = Time_duration.in_seconds dt in
  let moved =
    finished ~sure:track.sure ~axes:track.axes ~hits:track.hits
      ~unseen_for:Time_duration.(track.unseen_for + dt)
      ~seen_for:track.seen_for
      (Axis_filter.predict ~dt:dt_s track.a)
      (Axis_filter.predict ~dt:dt_s track.c)
  in
  {
    moved with
    last_at = track.last_at;
    unsure_for = Time_duration.(track.unsure_for + dt);
  }

let forget_after (scale : Track_scale.t) seen_at track =
  Time_duration.of_ms
    (if not (confirmed ~scale track) then scale.confirm_within_ms
     else if in_view scale.view seen_at then scale.forget_in_view_ms
     else scale.forget_out_of_view_ms)

let keep scale from track =
  let ((ahead, _) as seen_at) =
    Frame.seen_from from (track.along, track.across)
  in
  ahead >= -.forget_behind
  && track.unseen_for <= forget_after scale seen_at track

let moved ?(scale = fixed) ~from ~dt tracks =
  List.filter (keep scale from) (List.map (drift ~dt) tracks)

(* The filters along this heading: where a camera looks, its errors lie. *)
let facing heading t =
  if heading = t.axes then t
  else
    let by = Overworld_camera.radians (heading -. t.axes) in
    let a, c = Axis_filter.turned ~c:(cos by) ~s:(sin by) t.a t.c in
    { t with axes = heading; a; c }

(* How far a sighting is from a track, in its standard deviations; none
   outside the gate. A few readings can give a speed that is not so: then the
   next sighting is nearer to where it was seen last than to where that speed
   takes it. *)
let distance (scale : Track_scale.t) (va, vc) track (along, across) =
  let from (a, c) = Frame.along_axes track.axes (along -. a, across -. c) in
  let moves = from (track.along, track.across)
  and stands = from track.last_at in
  let off (ya, yc) = Float.hypot ya yc in
  let ya, yc =
    if scale.or_stands && off stands < off moves then stands else moves
  in
  let plain = Float.hypot ya yc in
  let d =
    sqrt ((ya *. ya /. (track.a.pp +. va)) +. (yc *. yc /. (track.c.pp +. vc)))
  in
  if plain <= gate.always then Some (Float.min d gate.sigmas)
  else if plain > scale.never || d > gate.sigmas then None
  else Some d

let seen_again track (va, vc) place =
  let along, across = Frame.along_axes track.axes place in
  finished ~sure:track.sure ~axes:track.axes ~hits:(track.hits + 1)
    ~unseen_for:no_time
    ~seen_for:Time_duration.(track.seen_for + track.unsure_for)
    (Axis_filter.update track.a along va)
    (Axis_filter.update track.c across vc)

(* A sighting [unsure_for] after the last, as unsure as its new part. *)
let repeated (scale : Track_scale.t) track (va, vc) =
  let since = Float.max 1. (Time_duration.in_ms track.unsure_for) in
  let wider = Float.max 1. (scale.new_after_ms /. since) in
  (va *. wider, vc *. wider)

(* The sighting and the track of all these nearest each other. *)
let nearest (scale : Track_scale.t) var tracks places =
  let pair place track =
    distance scale (var place) track place
    |> Option.map (fun d -> (d, track, place))
  in
  let nearer best ((d, _, _) as pair) =
    match best with Some (b, _, _) when b <= d -> best | _ -> Some pair
  in
  places
  |> List.concat_map (fun place -> List.filter_map (pair place) tracks)
  |> List.fold_left nearer None

(* A sighting's error is mostly along the line of sight: the feet's row jumps
   when wings or legs move, and when the camera tilts. *)
let least_distance = 0.1

let beside_line_of_sight (scale : Track_scale.t) from track place =
  let from_camera p =
    let ahead, side = Frame.seen_from from p in
    (ahead +. scale.camera.behind, side)
  in
  let ta, tc = from_camera (track.along, track.across)
  and pa, pc = from_camera place in
  Float.abs ((ta *. pc) -. (tc *. pa))
  /. Float.max least_distance (Float.hypot ta tc)

let in_line (scale : Track_scale.t) from tracks ((along, across) as p) =
  let off t = Float.hypot (along -. t.along) (across -. t.across) in
  let same slack t =
    off t <= scale.never && beside_line_of_sight scale from t p <= slack
  in
  Option.map (fun slack -> List.filter (same slack) tracks) scale.in_line
  |> Option.value ~default:[]
  |> List.sort (fun a b -> Float.compare (off a) (off b))
  |> fun near -> List.nth_opt near 0

type matching = {
  unseen : track list;
  found : track list;
  left : (float * float) list;  (** sightings of no track yet *)
  sure : (float * float) list;  (** those that are a Pokémon's for certain *)
}

let variance (scale : Track_scale.t) ~from place =
  Track_scale.measured_variance scale.camera (Frame.seen_from from place)

let found_at m p (track : track) =
  let track =
    if List.memq p m.sure then { track with sure = true } else track
  in
  { m with found = track :: m.found }

let found_again m p (track : track) (again : track) =
  let again = { again with sure = again.sure || track.sure } in
  let unseen = List.filter (fun t -> t != track) m.unseen in
  found_at { m with unseen } p again

(* The nearest pair first: in any other order one of two near each other may take
   the other's track, and leave that one new in every look. *)
let rec place_all (scale : Track_scale.t) ~from m =
  let var = variance scale ~from in
  match nearest scale var m.unseen m.left with
  | None -> m
  | Some (_, track, p) ->
      let again = seen_again track (repeated scale track (var p)) p in
      let left = List.filter (fun q -> q != p) m.left in
      place_all scale ~from (found_again { m with left } p track again)

(* As one seen for the first time: its speed is not known. *)
let started scale ~(from : Frame.t) ~hits ~seen_for p =
  let va, vc = variance scale ~from p in
  let along, across = Frame.along_axes from.heading p in
  finished ~axes:from.heading ~hits ~unseen_for:no_time ~seen_for
    (Axis_filter.fresh along va)
    (Axis_filter.fresh across vc)

let place_left scale ~from m p =
  match in_line scale from m.unseen p with
  | Some t ->
      let seen_for = Time_duration.(t.seen_for + t.unsure_for) in
      found_again m p t (started scale ~from ~hits:(t.hits + 1) ~seen_for p)
  | None -> found_at m p (started scale ~from ~hits:1 ~seen_for:no_time p)

let seen ?(scale = fixed) ~(from : Frame.t) ?(sure = []) tracks places =
  let all =
    let unseen = List.map (facing from.heading) tracks in
    place_all scale ~from { unseen; found = []; left = sure @ places; sure }
  in
  let m = List.fold_left (place_left scale ~from) all all.left in
  m.found @ m.unseen

(* A near Pokémon is hidden by a subtitle or a companion for a moment; it is
   not kept for ever where a companion runs. *)
let glimpsed_ms = 1500.

let glimpsed ?(scale = fixed) tracks places =
  let at track (along, across) =
    Float.hypot (track.along -. along) (track.across -. across) <= gate.always
  in
  let still track =
    if
      confirmed ~scale track
      && track.unsure_for <= Time_duration.of_ms glimpsed_ms
      && List.exists (at track) places
    then { track with unseen_for = no_time }
    else track
  in
  List.map still tracks

let carried ~(from : Frame.t) ~(onto : Frame.t) tracks =
  let carried t =
    let at = Frame.carried ~from ~onto in
    let ((along, across) as place) = at (t.along, t.across)
    and axes = t.axes +. onto.heading -. from.heading in
    let a, c = Frame.along_axes axes place in
    let last_at = at t.last_at in
    let a = { t.a with pos = a } and c = { t.c with pos = c } in
    { t with along; across; axes; a; c; last_at }
  in
  List.map carried tracks
