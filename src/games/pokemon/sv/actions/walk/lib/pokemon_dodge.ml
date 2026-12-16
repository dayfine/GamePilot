module Tracks = Pokemon_tracks

type pokemon = Meadow_camera.pokemon = { ahead : float; side : float }

let ground_position = Meadow_camera.ground_position
let radians = Meadow_camera.radians
let ms_per_s = Tracks.ms_per_s
let half_turn_deg = 180.

(* How wide a Pokémon is passed. One standing may face the walk and notice it
   (about 2.5 s of running off in the simulator's model): pass beyond that,
   since one that charges runs faster than the player. One walking goes its
   own way: in the hand drive such were passed 0.6 to 1.3 s off, no battle. *)
type keep_away = { standing : float; walking_by : float }

let keep_away = { standing = 2.0; walking_by = 1.2 }

type t = {
  gone : float;  (** along the line *)
  off_line : float;
  length : float;  (** the line's, to the leg's end *)
  tracks : Tracks.track list;
  held : float;
}

let start ~length = { gone = 0.; off_line = 0.; length; tracks = []; held = 0. }
let on_line = start ~length:Float.infinity
let off_line t = t.off_line

let seen t pokemon =
  let place p = (t.gone +. p.ahead, t.off_line +. p.side) in
  { t with tracks = Tracks.seen t.tracks (List.map place pokemon) }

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
  max_steps : int;  (** up to a quarter turn, for the way to a leg's end *)
  back_deg : float;  (** the turn back onto the line *)
}

let turns = { step_deg = 10.; max_steps = 9; back_deg = 20. }

type reach = {
  horizon : float;  (** how far ahead a turn is judged *)
  look_ahead : float;  (** the walk heads for the line's point this far on *)
  max_off : float;  (** rocks stand beside the line: no farther off it *)
  wide_pass : float;  (** a Pokémon passed this wide sees the player less *)
  pass_ahead : float;  (** a walking one farther than this is no worry *)
  walking : float;  (** a track slower than this stands *)
  on_line_within : float;
}

let reach =
  {
    horizon = 3.5;
    look_ahead = 3.;
    max_off = 3.;
    wide_pass = 2.;
    pass_ahead = 7.;
    walking = 0.2;
    on_line_within = 0.05;
  }

(* Degrees of turn each fault costs: changing sides (at most, and never more
   than the turn held, so a slight turn that only widened a pass does not
   choose the side), a pass nearer than [wide_pass], and one in front of a
   walking Pokémon. *)
type costs = { switch : float; narrow : float; front : float }

let costs = { switch = 25.; narrow = 30.; front = 40. }
let clamp ~most v = Float.max (-.most) (Float.min most v)

(* Where the path turned by [deg] comes nearest a track within the horizon,
   the track moving on at its own speed: the track from the walk then, along
   and across the line. *)
let nearest_pass t deg (track : Tracks.track) =
  let a = radians deg in
  let va, vc = track.moving in
  let ra = track.along -. t.gone and rc = track.across -. t.off_line in
  let da = cos a -. va and dc = sin a -. vc in
  let closing = (ra *. da) +. (rc *. dc)
  and speed2 = (da *. da) +. (dc *. dc) in
  let at =
    if speed2 <= 0. then 0.
    else Float.max 0. (Float.min reach.horizon (closing /. speed2))
  in
  (ra -. (da *. at), rc -. (dc *. at))

let clearance t deg =
  List.fold_left
    (fun least track ->
      if Tracks.confirmed track then
        let along, across = nearest_pass t deg track in
        Float.min least (Float.hypot along across)
      else least)
    Float.infinity t.tracks

let walking_track (track : Tracks.track) =
  let va, vc = track.moving in
  Float.hypot va vc >= reach.walking

let keep_away_from track =
  if walking_track track then keep_away.walking_by else keep_away.standing

(* By how much the path turned by [deg] keeps outside every track's gap;
   negative when it comes inside one. *)
let margin t deg =
  List.fold_left
    (fun least track ->
      if Tracks.confirmed track then
        let along, across = nearest_pass t deg track in
        Float.min least (Float.hypot along across -. keep_away_from track)
      else least)
    Float.infinity t.tracks

(* Whether the path turned by [deg] passes in front of a walking track coming
   on at the walk: it is let by instead, the walk going round behind it. *)
let crosses_in_front t deg (track : Tracks.track) =
  let va, vc = track.moving in
  let along, across = nearest_pass t deg track in
  Tracks.confirmed track && walking_track track
  && Float.hypot along across < reach.pass_ahead
  && (along *. va) +. (across *. vc) < 0.

let max_turn = turns.step_deg *. float_of_int turns.max_steps

(* The turn that heads for the line's point [look_ahead] on, and for the leg's
   end point once that is nearer: a detour ends where the leg does. *)
let to_line t =
  let on = Float.min reach.look_ahead (t.length -. t.gone) in
  clamp ~most:max_turn
    (-.(Float.atan2 t.off_line on *. half_turn_deg /. Float.pi))

(* The turn that heads straight for the leg's end point, behind the walk if it
   ran past it, in whole steps. *)
let to_end t =
  let deg =
    -.(Float.atan2 t.off_line (t.length -. t.gone) *. half_turn_deg /. Float.pi)
  in
  turns.step_deg *. Float.round (deg /. turns.step_deg)

let end_gap t =
  if t.length = Float.infinity then Float.abs t.off_line
  else Float.hypot (t.length -. t.gone) t.off_line

let to_end_ms t = end_gap t *. ms_per_s

let candidates =
  List.init
    ((2 * turns.max_steps) + 1)
    (fun i -> turns.step_deg *. float_of_int (i - turns.max_steps))

(* A turn may not take the walk past [max_off] within the next second. *)
let allowed t deg =
  Float.abs (t.off_line +. sin (radians deg)) < reach.max_off
  || deg *. t.off_line <= 0.

let cost t ~goal deg =
  let room = clearance t deg in
  let switch =
    if t.held *. deg < 0. then Float.min costs.switch (Float.abs t.held) else 0.
  and front =
    if List.exists (crosses_in_front t deg) t.tracks then costs.front else 0.
  and narrow =
    if room >= reach.wide_pass then 0.
    else
      costs.narrow *. Float.min 1. ((reach.wide_pass -. room) /. reach.wide_pass)
  in
  Float.abs (deg -. goal) +. switch +. front +. narrow

let best ~by = function
  | [] -> None
  | first :: rest ->
      Some (List.fold_left (fun b d -> if by d < by b then d else b) first rest)

(* The clear turn nearest the way back to the line; with none clear, the one
   that passes widest. *)
let steer t =
  let goal = to_line t in
  let options = List.filter (allowed t) candidates in
  let clear = List.filter (fun d -> margin t d >= 0.) options in
  match best ~by:(cost t ~goal) clear with
  | Some deg -> deg
  | None ->
      Option.value ~default:0.
        (best ~by:(fun d -> (-.margin t d, cost t ~goal d)) options)

(* One step at least: the last of the way back is not rounded away. *)
let back_to_line t =
  let back = to_line t in
  let steps = Float.round (back /. turns.step_deg) in
  turns.step_deg *. if steps = 0. then Float.copy_sign 1. back else steps

let turn t _pokemon =
  if List.exists Tracks.confirmed t.tracks then
    let deg = steer t in
    if Float.abs deg < turns.step_deg /. 2. then 0. else deg
  else if Float.abs t.off_line <= reach.on_line_within then 0.
  else back_to_line t

let clear_of p =
  let believed =
    Tracks.standing ~along:p.ahead ~across:p.side ~hits:Tracks.confirm_hits
  in
  if p.ahead <= 0. then 0. else steer { on_line with tracks = [ believed ] }

let back_ms t = Float.abs t.off_line /. sin (radians turns.back_deg) *. ms_per_s
let progress ~deg ~ms = ms *. cos (radians deg)

let moved t ~dt_ms ~deg =
  let a = radians deg and s = dt_ms /. ms_per_s in
  let gone = t.gone +. (cos a *. s) and off_line = t.off_line +. (sin a *. s) in
  {
    t with
    gone;
    off_line;
    held = deg;
    tracks = Tracks.moved ~walk:(gone, off_line) ~dt_ms t.tracks;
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
