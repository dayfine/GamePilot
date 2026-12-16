module Tracks = Pokemon_tracks

type pokemon = Meadow_camera.pokemon = { ahead : float; side : float }

let ground_position = Meadow_camera.ground_position
let radians = Meadow_camera.radians
let ms_per_s = Tracks.ms_per_s
let half_turn_deg = 180.

(* Player and Pokémon are discs on the ground. A battle starts when their
   centres come within [contact]; the walk keeps [margin] more, two and a half
   player widths (a player is about 0.1 s of running wide). *)
type safety = { contact : float; margin : float }

let safety = { contact = 0.35; margin = 0.25 }
let need = safety.contact +. safety.margin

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
  {
    t with
    tracks =
      Tracks.seen ~from:(t.gone, t.off_line) t.tracks (List.map place pokemon);
  }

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
  on_line_within : float;
}

let reach =
  { horizon = 2.; look_ahead = 3.; max_off = 3.; on_line_within = 0.05 }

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
  let a = radians deg in
  let va, vc = Tracks.speed ~walk:(t.gone, t.off_line) track in
  let ra = track.along -. t.gone and rc = track.across -. t.off_line in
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
   is enough. *)
type roomy = { standing_room : float; roomy_horizon : float }

let roomy = { standing_room = 1.2; roomy_horizon = 3.5 }

(* A track slower than this stands. *)
let walking_speed = 0.2

let need_of t ~wide (track : Tracks.track) =
  let va, vc = Tracks.speed ~walk:(t.gone, t.off_line) track in
  if wide && Float.hypot va vc < walking_speed then need +. roomy.standing_room
  else need

let margin ?(wide = false) t deg =
  List.fold_left
    (fun least track ->
      if Tracks.confirmed track then
        let horizon = if wide then roomy.roomy_horizon else reach.horizon in
        let along, across = nearest_pass ~horizon t deg track in
        Float.min least (Float.hypot along across -. need_of t ~wide track)
      else least)
    Float.infinity t.tracks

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

(* Whether the path turned by [deg] passes in front of a walking track: it
   comes nearest while the track is still coming on at it. *)
let crosses_in_front t deg (track : Tracks.track) =
  let va, vc = Tracks.speed ~walk:(t.gone, t.off_line) track in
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

(* The turn nearest the way back to the line that passes standing Pokémon
   roomily; else one that keeps the plain margin; else the one that passes
   widest. *)
let steer t =
  let goal = to_line t in
  let options = List.filter (allowed t) candidates in
  let clear wide = List.filter (fun d -> margin ~wide t d >= 0.) options in
  let first_of = List.find_map (best ~by:(cost t ~goal)) in
  match first_of [ clear true; clear false ] with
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
  let t = { on_line with tracks = [ believed ] } in
  if p.ahead <= 0. || margin ~wide:true t 0. >= 0. then 0.
  else
    Option.value ~default:0.
      (best
         ~by:(fun d -> (-.margin ~wide:true t d, cost t ~goal:0. d))
         (List.filter (allowed t) candidates))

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
