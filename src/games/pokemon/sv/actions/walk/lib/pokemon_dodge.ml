module Tracks = Pokemon_tracks
module Path = Recorded_path

type pokemon = Meadow_camera.pokemon = { ahead : float; side : float }

let ground_position = Meadow_camera.ground_position
let radians = Meadow_camera.radians
let ms_per_s = Tracks.ms_per_s

(* Player and Pokémon are discs on the ground. A battle starts when their
   centres come within [contact]; the walk keeps [margin] more, two and a half
   player widths (a player is about 0.1 s of running wide). *)
type safety = { contact : float; margin : float }

let safety = { contact = 0.35; margin = 0.25 }
let need = safety.contact +. safety.margin

(* The walk's place and the ground's things are kept on the plane of
   {!Recorded_path}. *)
type t = {
  pose : Walk_pose.t;
  tracks : Tracks.track list;
  rocks : (float * float) list;  (** ground not to run on *)
  held : float;
  hazards : Plane_hazards.t;  (** the plane's, in the line's frame *)
  goal_side : float;  (** the way's next turn: 1 right, -1 left, 0 none *)
}

let on_path ?(hazards = Plane_hazards.none) ?(goal_side = 0.) path =
  {
    pose = Walk_pose.on_path path;
    tracks = [];
    rocks = [];
    held = 0.;
    hazards;
    goal_side;
  }

let start ~length = on_path (Path.straight ~length)
let on_line = start ~length:Float.infinity
let place t = Walk_pose.place t.pose
let off_line t = (place t).across
let reckoned t = Walk_pose.at t.pose
let on_plane t p = Walk_pose.on_plane t.pose ~ahead:p.ahead ~side:p.side
let at t = Walk_pose.at t.pose
let heading t = Walk_pose.heading t.pose
let camera t = Walk_pose.camera t.pose

let seen t pokemon =
  {
    t with
    tracks = Tracks.seen ~from:(at t) t.tracks (List.map (on_plane t) pokemon);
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
  max_steps : int;  (** up to 60 deg for a wall; normal dodges stay small *)
}

let turns = { step_deg = 5.; max_steps = 12 }

type reach = {
  horizon : float;  (** how far ahead a turn is judged *)
  max_off : float;  (** rocks stand beside the line: no farther off it *)
  on_line_within : float;
}

let reach = { horizon = 2.; max_off = 3.; on_line_within = 0.10 }

(* Degrees of turn each fault costs: a change of side (at most, and never
   more than the turn held, so a slight turn does not choose the side), and a
   path in front of a Pokémon walking across it, which is let pass instead. *)
type costs = { switch : float; front : float }

(* And a dodge to the side away from the way's next turn, so that a herd on
   the side the way turns to is passed on that side when it costs little
   more (A1). *)
let costs = { switch = 30.; front = 40. }
let off_goal_side = 10.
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

let roomy = { standing_room = 0.5; roomy_horizon = 3.5 }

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

(* The plane's hazards: a dodge never turns toward one ({!Plane_hazards.keep}),
   and within that of one never heads nearer it. *)
let hazard_margin t deg =
  Plane_hazards.margin t.hazards ~at:(at t)
    ~heading:(heading t +. deg)
    ~horizon:reach.horizon

let hazard_ok t deg = hazard_margin t deg >= 0.

(* A run from a "!" keeps 1 s off every hazard for as long as it is held. *)
type escape_room = { escape_keep : float; escape_horizon : float }

let escape_room_of = { escape_keep = 1.; escape_horizon = 2. }

let escape_room t deg =
  Plane_hazards.margin ~keep:escape_room_of.escape_keep t.hazards ~at:(at t)
    ~heading:(heading t +. deg)
    ~horizon:escape_room_of.escape_horizon

let margin ?wide t deg =
  Float.min (pokemon_margin ?wide t deg) (rock_margin t deg)

let max_turn = turns.step_deg *. float_of_int turns.max_steps
let in_steps deg = turns.step_deg *. Float.round (deg /. turns.step_deg)
let to_line t = clamp ~most:max_turn (Walk_pose.to_line t.pose)
let along_line t = Walk_pose.along_line t.pose

(* The turn that heads straight for the leg's end point, behind the walk if it
   ran past it, in whole steps. *)
let to_end t = in_steps (Walk_pose.to_end t.pose)
let end_gap t = Walk_pose.end_gap t.pose
let to_end_ms t = end_gap t *. ms_per_s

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

(* Prefer turns within [gentle_turn_deg] unless a wider turn is the only clear
   way past a wall of Pokémon. *)
let gentle_turn_deg = 35.

let cost t ~goal deg =
  let switch =
    if t.held *. deg < 0. then Float.min costs.switch (Float.abs t.held) else 0.
  and front =
    if List.exists (crosses_in_front t deg) t.tracks then costs.front else 0.
  and side = if t.goal_side *. deg < 0. then off_goal_side else 0.
  and sharp =
    Float.max 0. (Float.abs (deg -. along_line t) -. gentle_turn_deg)
  in
  Float.abs (deg -. goal) +. switch +. front +. side +. sharp

let best ~by = function
  | [] -> None
  | first :: rest ->
      Some (List.fold_left (fun b d -> if by d < by b then d else b) first rest)

(* The turn nearest the way back to the line that passes standing Pokémon
   roomily; else one that keeps the plain margin; else the one that passes
   widest. *)
let roomiest t =
  Option.value ~default:0. (best ~by:(fun d -> -.hazard_margin t d) candidates)

let steer t =
  let goal = to_line t in
  let options =
    List.filter (fun d -> allowed t (place t) d && hazard_ok t d) candidates
  in
  let clear wide = List.filter (fun d -> margin ~wide t d >= 0.) options in
  let first_of = List.find_map (best ~by:(cost t ~goal)) in
  match first_of [ clear true; clear false ] with
  | Some deg -> deg
  | None -> (
      match best ~by:(fun d -> (-.margin t d, cost t ~goal d)) options with
      | Some deg -> deg
      | None -> roomiest t)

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

let clear_turn t =
  let deg =
    if Float.abs (off_line t) <= reach.on_line_within then hold_line t
    else back_to_line t
  in
  if hazard_ok t deg then deg else steer t

let turn t _pokemon =
  if List.exists Tracks.confirmed t.tracks || ground_ahead t then
    let deg = steer t in
    if Float.abs deg < turns.step_deg /. 2. then 0. else deg
  else clear_turn t

let clear_of p =
  let believed =
    Tracks.standing ~along:p.ahead ~across:p.side ~hits:Tracks.confirm_hits
  in
  let t = { on_line with tracks = [ believed ] } in
  if p.ahead <= 0. || margin ~wide:true t 0. >= 0. then 0.
  else
    Option.value ~default:0.
      (best
         ~by:(fun d -> (-.margin ~wide:true t d, cost t ~goal:0. d))
         (List.filter (allowed t (place t)) candidates))

(* The turn nearest [want] whose way keeps clear of the ground, for a turn
   chosen for another reason (running from a "!"); [want] itself when no rock
   is near or none is clear. *)
let clear_of_ground t want =
  let clear d = rock_margin t d >= 0. && hazard_ok t d in
  if clear want then want
  else
    let nearest = best ~by:(fun d -> Float.abs (d -. want)) in
    match nearest (List.filter clear candidates) with
    | Some d -> d
    | None -> (
        match nearest (List.filter (hazard_ok t) candidates) with
        | Some d -> d
        | None -> if hazard_ok t want then want else roomiest t)

(* A detour still uses up some of the recording, so that a walk turned across
   or back along its line for long ends by its clock. *)
let least_progress = 0.4
let progress ~deg ~ms = ms *. Float.max least_progress (cos (radians deg))

let moved ?camera_turn ?stick t ~dt_ms ~deg =
  let pose = Walk_pose.moved ?camera_turn ?stick t.pose ~dt_ms ~deg in
  {
    t with
    pose;
    held = deg;
    tracks = Tracks.moved ~walk:(Walk_pose.at pose) ~dt_ms t.tracks;
  }

let along ~stick:(x, y) p =
  let a = Float.atan2 x y in
  {
    ahead = (p.ahead *. cos a) +. (p.side *. sin a);
    side = (p.side *. cos a) -. (p.ahead *. sin a);
  }

let turned deg (x, y) =
  let a = radians deg in
  ((x *. cos a) +. (y *. sin a), (y *. cos a) -. (x *. sin a))
