module Tracks = Pokemon_tracks

type t = {
  at : float * float;
  heading : float;
  pace : float * float;
  tracks : Tracks.track list;
  rocks : Rock_room.points;
  known : Rock_room.points;
}

let radians = Overworld_camera.radians
let scale = Tracks.by_tilt

(* A battle starts with the middles 0.2 to 0.25 apart.
   0.6 keeps two and a half times that: the reader's place is off by about 0.1
   to 0.2, and a Pokémon passed nearer than this shows its "!" too close to
   be run from. *)
let clearance = 0.6

(* How far ahead a way is judged, and the walk's own before a dodge ends: a
   Pokémon at the edge of the first is read now inside it, now outside. *)
let horizon = 2.6
let ending_horizon = 3.5

(* Further back than this and not seen for a while: the walk has passed it. *)
type passed = { behind : float; unseen_ms : float }

let passed = { behind = 0.3; unseen_ms = 200. }

let is_passed t (track : Tracks.track) =
  let a = radians t.heading and x, y = t.at in
  let ahead = ((track.along -. x) *. cos a) +. ((track.across -. y) *. sin a) in
  ahead < -.passed.behind
  && track.unseen_for > Units.Time_duration.of_ms passed.unseen_ms

let stands = (0., 0.)

(* One passed stands, as far as anyone knows. *)
let speed t track =
  if is_passed t track then stands
  else Tracks.speed ~scale ~pace:t.pace ~walk:t.at track

(* A speed is a guess from a few pictures: it may ask for more room, and never
   for less than the Pokémon needs if it stands where it is. *)
let speeds t track =
  let read = speed t track in
  if read = stands then [ stands ] else [ stands; read ]

(* Where the way comes nearest a track within the horizon, the track moving on
   at this speed: when, and the track from the walk then. *)
let nearest_pass ?(horizon = horizon) t deg (track : Tracks.track) (va, vc) =
  let a = radians (t.heading +. deg) and x, y = t.at in
  let ra = track.along -. x and rc = track.across -. y in
  let da = cos a -. va and dc = sin a -. vc in
  let closing = (ra *. da) +. (rc *. dc)
  and speed2 = (da *. da) +. (dc *. dc) in
  let at =
    if speed2 <= 0. then 0.
    else Float.max 0. (Float.min horizon (closing /. speed2))
  in
  (at, (ra -. (da *. at), rc -. (dc *. at)))

let believed t = List.filter (Tracks.confirmed ~scale) t.tracks

let all_passed t =
  match believed t with
  | [] -> false
  | tracks -> List.for_all (is_passed t) tracks

let least = List.fold_left Float.min Float.infinity

let pokemon_room ?horizon t deg =
  let room track speed =
    match nearest_pass ?horizon t deg track speed with
    | at, _ when at <= 0. -> Float.infinity
    | _, (along, across) -> Float.hypot along across -. clearance
  in
  let least_room track = least (List.map (room track) (speeds t track)) in
  least (List.map least_room (believed t))

(* The line is looked along in steps this long. *)
let line_step = 0.1

let line_room ?(horizon = horizon) t line =
  let line_steps = int_of_float (Float.round (horizon /. line_step)) in
  let gap (track : Tracks.track) (va, vc) s =
    let x, y = line s in
    Float.hypot (track.along +. (va *. s) -. x) (track.across +. (vc *. s) -. y)
  in
  let room track speed =
    let gap = gap track speed in
    let now = gap 0. in
    let later =
      List.init line_steps (fun i -> gap (line_step *. float_of_int (i + 1)))
      |> least
    in
    if later >= now then Float.infinity else later -. clearance
  in
  let least_room track = least (List.map (room track) (speeds t track)) in
  least (List.map least_room (believed t))

(* A rock seen may be misplaced far off; known ground is where it is. A turn
   comes late, and to run off a ledge loses the walk: it needs this much more. *)
let known_needs = 0.1

let room_at t ~after (x, y) =
  let apart (track : Tracks.track) (va, vc) =
    Float.hypot
      (track.along +. (va *. after) -. x)
      (track.across +. (vc *. after) -. y)
    -. clearance
  in
  let pokemon track = least (List.map (apart track) (speeds t track)) in
  Float.min
    (least (List.map pokemon (believed t)))
    (Float.min
       (Rock_room.at t.rocks (x, y))
       (Rock_room.at t.known (x, y) -. known_needs))

let known_room known pose ~horizon deg =
  let heading = Sv_motion.Walk_pose.heading pose +. deg in
  let way =
    { Sv_motion.Plane_frame.at = Sv_motion.Walk_pose.at pose; heading }
  in
  let straight s = Sv_motion.Plane_frame.placed way (s, 0.) in
  Rock_room.along ~horizon known straight -. known_needs

let several t = match believed t with _ :: _ :: _ -> true | _ -> false

let rock_room t line =
  Float.min
    (Rock_room.along t.rocks line)
    (Rock_room.along ~horizon t.known line -. known_needs)

let room t line = Float.min (line_room t line) (rock_room t line)

(* A track slower than this stands. *)
let walking_speed = 0.2

(* In front of a walking one is less good within this, clear or not. *)
let in_front_reach = 2. *. clearance

let crosses_in_front t deg =
  let in_front (track : Tracks.track) =
    let va, vc = speed t track in
    let at, (along, across) = nearest_pass t deg track (va, vc) in
    at > 0.
    && Float.hypot va vc >= walking_speed
    && Float.hypot along across < in_front_reach
    && (along *. va) +. (across *. vc) < 0.
  in
  List.exists in_front (believed t)
