module Tracks = Pokemon_tracks
module Path = Sv_motion.Recorded_path

type pokemon = Overworld_camera.pokemon = { ahead : float; side : float }

let ground_position = Overworld_camera.ground_position
let radians = Overworld_camera.radians

(* Player and Pokémon are discs on the ground. A battle starts when their
   centres come within [contact]; the walk keeps [margin] more, two and a half
   player widths (a player is about 0.1 s of running wide). *)
type safety = { contact : float; margin : float }

let safety = { contact = 0.35; margin = 0.25 }
let need = safety.contact +. safety.margin

(* The walk's place and the ground's things are kept on the plane of
   {!Sv_motion.Recorded_path}. *)
type t = {
  pose : Sv_motion.Walk_pose.t;
  tracks : Tracks.track list;
  rocks : (float * float) list;  (** ground not to run on *)
  held : float;
}

let on_path path =
  {
    pose = Sv_motion.Walk_pose.on_path path;
    tracks = [];
    rocks = [];
    held = 0.;
  }

let start ~length = on_path (Path.straight ~length)
let on_line = start ~length:Float.infinity
let place t = Sv_motion.Walk_pose.place t.pose
let off_line t = (place t).across

let on_plane t p =
  Sv_motion.Walk_pose.on_plane t.pose ~ahead:p.ahead ~side:p.side

let at t = Sv_motion.Walk_pose.at t.pose
let heading t = Sv_motion.Walk_pose.heading t.pose

(* The tracks are kept along the plane's heading 0, whichever way the walk
   looks. *)
let line_frame pose : Sv_motion.Plane_frame.t =
  { at = Sv_motion.Walk_pose.at pose; heading = 0. }

let seen t pokemon =
  {
    t with
    tracks =
      Tracks.seen ~from:(line_frame t.pose) t.tracks
        (List.map (on_plane t) pokemon);
  }

(* Ground not to run on (rock, wall, a drop's edge) is kept as points on the
   line's ground, a [rock_cell] each, while within [rock_kept]; [most_rocks]. *)
type rock_memory = { rock_cell : float; rock_kept : float; most_rocks : int }

let rock_memory = { rock_cell = 0.25; rock_kept = 2.5; most_rocks = 120 }
let cell v = Float.round (v /. rock_memory.rock_cell) *. rock_memory.rock_cell

let seen_rocks t rocks =
  let placed =
    List.map
      (fun p ->
        let x, y = on_plane t p in
        (cell x, cell y))
      rocks
  in
  let x, y = at t in
  let near (a, c) = Float.hypot (a -. x) (c -. y) in
  let kept = List.filter (fun r -> near r <= rock_memory.rock_kept) t.rocks in
  let all = List.sort_uniq compare (placed @ kept) in
  { t with rocks = List.filteri (fun i _ -> i < rock_memory.most_rocks) all }

let nearest pokemon =
  List.fold_left
    (fun best p ->
      match best with
      | Some b when Float.hypot b.ahead b.side <= Float.hypot p.ahead p.side ->
          best
      | _ -> Some p)
    None pokemon

type turns = {
  step_deg : float;
  max_steps : int;
      (** capped at 45 deg so a dodge never walks sideways off a ledge *)
}

let turns = { step_deg = 5.; max_steps = 9 }

type reach = {
  horizon : float;  (** how far ahead a turn is judged *)
  max_off : float;  (** rocks stand beside the line: no farther off it *)
  on_line_within : float;
}

let reach = { horizon = 2.; max_off = 3.; on_line_within = 0.05 }

(* Degrees of turn each fault costs: a change of side (at most, and never
   more than the turn held, so a slight turn does not choose the side), and a
   path in front of a Pokémon walking across it, which is let pass instead. *)
type costs = { switch : float; front : float }

let costs = { switch = 25.; front = 40. }
let clamp ~most v = Float.max (-.most) (Float.min most v)

(* Where the path turned by [deg] comes nearest a track within the horizon,
   the track moving on at its own speed: the track from the walk then, along
   and across the line. *)
let nearest_pass ?(horizon = reach.horizon) t deg (track : Tracks.track) =
  let a = radians (heading t +. deg) and x, y = at t in
  let va, vc = Tracks.speed ~walk:(x, y) track in
  let ra = track.along -. x and rc = track.across -. y in
  let da = cos a -. va and dc = sin a -. vc in
  let closing = (ra *. da) +. (rc *. dc)
  and speed2 = (da *. da) +. (dc *. dc) in
  let at =
    if speed2 <= 0. then 0.
    else Float.max 0. (Float.min horizon (closing /. speed2))
  in
  (ra -. (da *. at), rc -. (dc *. at))

(* By how much the path turned by [deg] keeps outside every track's disc and
   margin within the horizon; negative when it comes inside one. A Pokémon
   that cannot come that near within the horizon, however far it is, asks
   nothing. *)
(* A standing Pokémon may face the walk, notice it and charge: where there is
   room it is passed [standing_room] wider, judged over a longer horizon; where
   there is not (a gap between two, a rock beside the line) the plain margin
   is enough: just past the 1 s a Girafarig notices a player in any way. *)
type roomy = { standing_room : float; roomy_horizon : float }

let roomy = { standing_room = 0.25; roomy_horizon = 3.0 }

(* A track slower than this stands. *)
let walking_speed = 0.2

let need_of t ~wide (track : Tracks.track) =
  let va, vc = Tracks.speed ~walk:(at t) track in
  if wide && Float.hypot va vc < walking_speed then need +. roomy.standing_room
  else need

(* Ground does not move or see: less room and a shorter look ahead. *)
type ground_room = { rock_need : float; rock_horizon : float }

let ground_room = { rock_need = 0.2; rock_horizon = 1.5 }

(* How far the path turned by [deg] stays from the nearest rock within its
   look ahead, less the room it keeps. *)
let rock_margin t deg =
  let a = radians (heading t +. deg) and x, y = at t in
  let da = cos a and dc = sin a in
  List.fold_left
    (fun least (along, across) ->
      let ra = along -. x and rc = across -. y in
      let at =
        Float.max 0.
          (Float.min ground_room.rock_horizon ((ra *. da) +. (rc *. dc)))
      in
      Float.min least
        (Float.hypot (ra -. (da *. at)) (rc -. (dc *. at))
        -. ground_room.rock_need))
    Float.infinity t.rocks

let pokemon_margin ?(wide = false) t deg =
  List.fold_left
    (fun least track ->
      if Tracks.confirmed track then
        let horizon = if wide then roomy.roomy_horizon else reach.horizon in
        let along, across = nearest_pass ~horizon t deg track in
        Float.min least (Float.hypot along across -. need_of t ~wide track)
      else least)
    Float.infinity t.tracks

let margin ?wide t deg =
  Float.min (pokemon_margin ?wide t deg) (rock_margin t deg)

let max_turn = turns.step_deg *. float_of_int turns.max_steps
let in_steps deg = turns.step_deg *. Float.round (deg /. turns.step_deg)
let to_line t = clamp ~most:max_turn (Sv_motion.Walk_pose.to_line t.pose)
let along_line t = Sv_motion.Walk_pose.along_line t.pose

(* The turn that heads straight for the leg's end point, behind the walk if it
   ran past it, in whole steps. *)
let to_end t = in_steps (Sv_motion.Walk_pose.to_end t.pose)
let end_gap t = Sv_motion.Walk_pose.end_gap t.pose
let to_end_ms t = Units.Time_duration.(in_ms (of_seconds (end_gap t)))

let candidates =
  List.init
    ((2 * turns.max_steps) + 1)
    (fun i -> turns.step_deg *. float_of_int (i - turns.max_steps))

(* A turn may not take the walk past [max_off] within the next second. *)
let allowed t (pl : Path.place) deg =
  let off = Path.wrap (heading t +. deg -. pl.heading) in
  Float.abs (pl.across +. sin (radians off)) < reach.max_off
  || off *. pl.across <= 0.

(* Whether the path turned by [deg] passes in front of a walking track: it
   comes nearest while the track is still coming on at it. *)
let crosses_in_front t deg (track : Tracks.track) =
  let va, vc = Tracks.speed ~walk:(at t) track in
  let along, across = nearest_pass ~horizon:roomy.roomy_horizon t deg track in
  Tracks.confirmed track
  && Float.hypot va vc >= walking_speed
  && Float.hypot along across < need +. roomy.standing_room
  && (along *. va) +. (across *. vc) < 0.

let cost t ~goal deg =
  let switch =
    if t.held *. deg < 0. then Float.min costs.switch (Float.abs t.held) else 0.
  and front =
    if List.exists (crosses_in_front t deg) t.tracks then costs.front else 0.
  in
  Float.abs (deg -. goal) +. switch +. front

let best ~by = function
  | [] -> None
  | first :: rest ->
      Some (List.fold_left (fun b d -> if by d < by b then d else b) first rest)

(* Prefer gentle turns within +/-35 degrees when they clear a Pokémon, falling
   back to wider angles only when a wall of Pokémon blocks every gentle path. *)
let gentle_max_deg = 35.

let steer t =
  let goal = to_line t in
  let options = List.filter (allowed t (place t)) candidates in
  let gentle = List.filter (fun d -> Float.abs d <= gentle_max_deg) options in
  let clear wide opts = List.filter (fun d -> margin ~wide t d >= 0.) opts in
  let tiers =
    [
      clear true gentle;
      clear false gentle;
      clear true options;
      clear false options;
    ]
  in
  match List.find_map (best ~by:(cost t ~goal)) tiers with
  | Some deg -> deg
  | None ->
      Option.value ~default:0.
        (best ~by:(fun d -> (-.margin t d, cost t ~goal d)) options)

(* Whole steps off the line's heading, one at least: the last of the way back
   is not rounded away. *)
let back_to_line t =
  let along = along_line t in
  let back = to_line t -. along in
  let steps = Float.round (back /. turns.step_deg) in
  along
  +. (turns.step_deg *. if steps = 0. then Float.copy_sign 1. back else steps)

(* Ground blocks the way: the turn held, or the way back, would come onto it. *)
let ground_ahead t = rock_margin t t.held < 0. || rock_margin t (to_line t) < 0.

(* On the line the turn held is kept while it runs within [hold_slack] degrees
   of the line: each new turn is a new batch. *)
let hold_slack = 3.

let hold_line t =
  let along = along_line t in
  if Float.abs (along -. t.held) <= hold_slack then t.held else along

let avoiding t = List.exists Tracks.confirmed t.tracks

let turn t _pokemon =
  if avoiding t || ground_ahead t then
    let deg = steer t in
    if Float.abs deg < turns.step_deg /. 2. then 0. else deg
  else if Float.abs (off_line t) <= reach.on_line_within then hold_line t
  else back_to_line t

let clear_of_max = 45.

let clear_of_rank t d =
  let m = margin ~wide:true t d in
  if m >= 0. then (false, Float.abs d) else (true, -.m)

let clear_of p =
  let open Tracks in
  let t =
    {
      on_line with
      tracks = [ standing ~along:p.ahead ~across:p.side ~hits:confirm_hits ];
    }
  in
  if p.ahead <= 0. || margin ~wide:true t 0. >= 0. then 0.
  else
    let ok d = Float.abs d <= clear_of_max in
    Option.value ~default:0.
      (best ~by:(clear_of_rank t) (List.filter ok candidates))

(* The turn nearest [want] whose way keeps clear of the ground, for a turn
   chosen for another reason (running from a "!"); [want] itself when no rock
   is near or none is clear. *)
let clear_of_ground t want =
  if rock_margin t want >= 0. then want
  else
    let clear = List.filter (fun d -> rock_margin t d >= 0.) candidates in
    Option.value ~default:want (best ~by:(fun d -> Float.abs (d -. want)) clear)

(* A detour still uses up some of the recording, so that a walk turned across
   or back along its line for long ends by its clock. *)
let least_progress = 0.4
let progress ~deg ~ms = ms *. Float.max least_progress (cos (radians deg))

let moved ?camera_turn ?stick t ~dt_ms ~deg =
  let pose = Sv_motion.Walk_pose.moved ?camera_turn ?stick t.pose ~dt_ms ~deg in
  {
    t with
    pose;
    held = deg;
    tracks =
      Tracks.moved ~from:(line_frame pose)
        ~dt:(Units.Time_duration.of_ms dt_ms)
        t.tracks;
  }

let origin = (0., 0.)

let along ~stick:(x, y) p =
  let heading = Sv_motion.Recorded_path.bearing origin (y, x) in
  let ahead, side =
    Sv_motion.Plane_frame.seen_from { at = origin; heading } (p.ahead, p.side)
  in
  { ahead; side }

let turned deg (x, y) =
  let y, x =
    Sv_motion.Plane_frame.placed { at = origin; heading = deg } (y, x)
  in
  (x, y)
