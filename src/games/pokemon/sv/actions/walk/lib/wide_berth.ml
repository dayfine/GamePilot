type pokemon = { ahead : float; side : float }

(* The walking camera, fitted to tracks of Pokémon the player ran at: focal
   length in pixels of the 1920x1080 frame, the camera's distance behind and
   height above the player in seconds of running, its pitch, and the row of the
   player's feet. *)
let focal_px = 1400.
let behind = 1.9
let pitch_deg = 16.
let feet_row = 870.
let centre_x = 960.
let centre_y = 540.
let half_turn_deg = 180.
let radians deg = deg *. Float.pi /. half_turn_deg
let pitch = radians pitch_deg
let height = behind *. tan (pitch +. atan ((feet_row -. centre_y) /. focal_px))

(* A ray this close to level meets the ground too far off to place. *)
let min_dip = 0.02

(* How tall the colour of the smallest and of the tallest Pokémon of the meadow
   stands, in seconds of running (a Raichu's 0.8 m and a Girafarig's 1.5 m, the
   player running 5 m a second): its height on screen bounds how far it is. *)
let shortest = 0.15
let tallest = 0.33

(* Where the feet's ray meets level ground, from the camera's foot, and how
   deep in the view; none for a ray that does not come down. *)
let on_level_ground v =
  let slope = (v -. centre_y) /. focal_px in
  let dip = sin pitch +. (slope *. cos pitch) in
  if dip <= min_dip then None
  else
    let from_camera = height *. (cos pitch -. (slope *. sin pitch)) /. dip in
    Some (from_camera, (from_camera *. cos pitch) +. (height *. sin pitch))

(* The feet's row places a Pokémon on level ground only: one on lower ground
   is drawn low, as if beside the player (run c's Girafarig read 0.2 s ahead at
   5 s), one on a rise high, as if far. So the depth the row gives is kept
   within what the Pokémon's height on screen allows. *)
let ground_position (s : Sv_readers.Meadow_pokemon.sighting) =
  let u, v = Sv_readers.Meadow_pokemon.feet s in
  let nearest = focal_px *. shortest /. s.h
  and farthest = focal_px *. tallest /. s.h in
  let place ~from_camera ~depth =
    Some
      {
        ahead = from_camera -. behind;
        side = (u -. centre_x) *. depth /. focal_px;
      }
  in
  match on_level_ground v with
  | None -> place ~from_camera:(nearest *. cos pitch) ~depth:nearest
  | Some (from_camera, depth) ->
      let kept = Float.min farthest (Float.max nearest depth) in
      place ~from_camera:(from_camera *. kept /. depth) ~depth:kept

(* Pokémon farther than this are passed by choosing the line, not by a turn. *)
let reach = 7.

(* In the hand drive a Girafarig that showed its "!" was passed 0.6 to 1.3 s of
   running to the side, with no battle. *)
let berth = 1.2
let ms_per_s = 1000.
let on_line_within = 0.05

(* A Pokémon the walk has seen, placed along its line ([along], seconds of
   running from the leg's start) and to the right of it ([across]): it is kept
   after it leaves the view, beside or behind the player, where the camera does
   not show it. *)
type track = {
  along : float;
  across : float;
  hits : int;
  unseen_ms : float;
  moving : float * float;  (** its own speed along and across the line *)
  was : float * float;
      (** where it stood [was_ms] ago, to measure that speed *)
  was_ms : float;
  timed : bool;  (** whether that speed has been measured yet *)
}

type t = {
  gone : float;  (** along the line *)
  off_line : float;
  length : float;  (** the line's, to the leg's end *)
  tracks : track list;
  held : float;
}

let start ~length = { gone = 0.; off_line = 0.; length; tracks = []; held = 0. }
let on_line = start ~length:Float.infinity
let off_line t = t.off_line

(* A sighting within this of a track is that Pokémon again. *)
let same_within = 0.9

(* A lone frame's blob is not acted on: a track counts from its second
   sighting. *)
let confirmed track = track.hits >= 2

(* A track not seen again is forgotten after this long when the camera should
   show it, and this long when it stands outside the view. *)
let forget_in_view_ms = 500.
let forget_out_of_view_ms = 5000.

(* A first sighting not repeated within this long was a stray blob. *)
let confirm_within_ms = 300.

(* Half the camera's view across, as a slope, with a margin for a Pokémon cut
   by the frame's side. *)
let view_slope = 0.55
let view_from = 0.8

(* A Pokémon's own speed is measured between sightings this far apart; over
   less the readings' noise is larger than its walk. *)
let speed_over_ms = 400.
let max_speed = 1.5

let in_view t track =
  let ahead = track.along -. t.gone and side = track.across -. t.off_line in
  ahead > view_from && Float.abs side < ahead *. view_slope

let passed t track = track.along -. t.gone < -.reach /. 2.
let clamp ~most v = Float.max (-.most) (Float.min most v)

(* The track moved on by its own speed for [dt_ms]. *)
let drift ~dt_ms track =
  let va, vc = track.moving in
  {
    track with
    along = track.along +. (va *. dt_ms /. ms_per_s);
    across = track.across +. (vc *. dt_ms /. ms_per_s);
    unseen_ms = track.unseen_ms +. dt_ms;
    was_ms = track.was_ms +. dt_ms;
  }

let keep t track =
  (not (passed t track))
  && track.unseen_ms
     <=
     if not (confirmed track) then confirm_within_ms
     else if in_view t track then forget_in_view_ms
     else forget_out_of_view_ms

(* A track seen again at ([along], [across]). *)
let seen_again track ~along ~across =
  let seen =
    { track with along; across; hits = track.hits + 1; unseen_ms = 0. }
  in
  if track.was_ms < speed_over_ms then seen
  else
    let per_s d = clamp ~most:max_speed (d /. track.was_ms *. ms_per_s) in
    let va, vc = track.moving and wa, wc = track.was in
    (* The first measure whole, the later ones averaged in. *)
    let mix v w = if track.timed then (v +. w) /. 2. else w in
    {
      seen with
      moving = (mix va (per_s (along -. wa)), mix vc (per_s (across -. wc)));
      was = (along, across);
      was_ms = 0.;
      timed = true;
    }

let seen t pokemon =
  let place (tracks, fresh) p =
    let along = t.gone +. p.ahead and across = t.off_line +. p.side in
    let near track =
      Float.hypot (track.along -. along) (track.across -. across) <= same_within
    in
    match List.partition near tracks with
    | track :: also, rest ->
        (rest @ also, seen_again track ~along ~across :: fresh)
    | [], rest ->
        ( rest,
          {
            along;
            across;
            hits = 1;
            unseen_ms = 0.;
            moving = (0., 0.);
            was = (along, across);
            was_ms = 0.;
            timed = false;
          }
          :: fresh )
  in
  let old, fresh = List.fold_left place (t.tracks, []) pokemon in
  { t with tracks = fresh @ old }

let nearest pokemon =
  List.fold_left
    (fun best p ->
      match best with
      | Some b when Float.hypot b.ahead b.side <= Float.hypot p.ahead p.side ->
          best
      | _ -> Some p)
    None pokemon

let turn_step_deg = 10.

(* Up to a quarter turn: at the leg's end the way to its end point can be
   straight across the line. *)
let max_turn_steps = 9

(* How far ahead a turn is judged, in seconds of running. *)
let horizon = 3.5

(* The walk heads for the point of its line this far ahead of it. *)
let look_ahead = 3.

(* A detour this far off the line turns no farther from it: the walk's place
   is known only along its line, and rocks stand beside it. *)
let max_off = 3.

(* A Pokémon passed this wide does not see the player as often. *)
let wide_pass = 2.

(* Where the path turned by [deg] comes nearest a track within the horizon,
   the track moving on at its own speed: the track from the walk then, along
   and across the line. *)
let nearest_pass t deg track =
  let a = radians deg in
  let va, vc = track.moving in
  let ra = track.along -. t.gone and rc = track.across -. t.off_line in
  let da = cos a -. va and dc = sin a -. vc in
  let closing = (ra *. da) +. (rc *. dc)
  and speed2 = (da *. da) +. (dc *. dc) in
  let at =
    if speed2 <= 0. then 0.
    else Float.max 0. (Float.min horizon (closing /. speed2))
  in
  (ra -. (da *. at), rc -. (dc *. at))

let miss t deg track =
  let along, across = nearest_pass t deg track in
  Float.hypot along across

let clearance t deg =
  List.fold_left
    (fun least track ->
      if confirmed track then Float.min least (miss t deg track) else least)
    Float.infinity t.tracks

(* A track slower than this stands. *)
let walking = 0.2

(* Whether the path turned by [deg] passes in front of a walking track, the
   track coming on at the walk as they pass: it is let by instead, the walk
   going round behind it. *)
let crosses_in_front t deg track =
  let va, vc = track.moving in
  let along, across = nearest_pass t deg track in
  Float.hypot va vc >= walking
  && Float.hypot along across < reach
  && (along *. va) +. (across *. vc) < 0.

let in_front t deg =
  List.exists
    (fun track -> confirmed track && crosses_in_front t deg track)
    t.tracks

(* The turn that heads for the line's point [look_ahead] on, and for the leg's
   end point once that is nearer: a detour ends where the leg does, not past
   it. *)
let to_line t =
  let on = Float.min look_ahead (t.length -. t.gone) in
  clamp
    ~most:(turn_step_deg *. float_of_int max_turn_steps)
    (-.(Float.atan2 t.off_line on *. half_turn_deg /. Float.pi))

let end_gap t =
  if t.length = Float.infinity then Float.abs t.off_line
  else Float.hypot (t.length -. t.gone) t.off_line

let to_end_ms t = end_gap t *. ms_per_s

let candidates =
  List.init
    ((2 * max_turn_steps) + 1)
    (fun i -> turn_step_deg *. float_of_int (i - max_turn_steps))

(* Changing sides costs as many degrees as the turn held, this many at most: a
   Pokémon dead ahead is passed on the side first chosen, and a slight turn
   that only widened a pass does not choose the side. *)
let switch_cost = 25.

(* A turn may not take the walk past [max_off] within the next second. *)
let allowed t deg =
  Float.abs (t.off_line +. sin (radians deg)) < max_off
  || deg *. t.off_line <= 0.

(* A pass nearer than {!wide_pass} costs up to [narrow_cost] degrees of turn,
   one in front of a walking Pokémon [front_cost]. *)
let narrow_cost = 30.
let front_cost = 40.

let cost t ~goal deg =
  let room = clearance t deg in
  Float.abs (deg -. goal)
  +. (if t.held *. deg < 0. then Float.min switch_cost (Float.abs t.held)
      else 0.)
  +. (if in_front t deg then front_cost else 0.)
  +.
  if room >= wide_pass then 0.
  else narrow_cost *. (wide_pass -. room) /. (wide_pass -. berth)

(* The clear turn nearest the way back to the line; with none clear, the one
   that passes widest. *)
let steer t =
  let goal = to_line t in
  let options = List.filter (allowed t) candidates in
  let clear = List.filter (fun d -> clearance t d >= berth) options in
  let best ~by = function
    | [] -> None
    | first :: rest ->
        Some
          (List.fold_left (fun b d -> if by d < by b then d else b) first rest)
  in
  match best ~by:(cost t ~goal) clear with
  | Some deg -> deg
  | None ->
      Option.value ~default:0.
        (best ~by:(fun d -> (-.clearance t d, cost t ~goal d)) options)

let turn t _pokemon =
  if List.exists confirmed t.tracks then
    let deg = steer t in
    if Float.abs deg < turn_step_deg /. 2. then 0. else deg
  else
    let back = to_line t in
    if Float.abs t.off_line <= on_line_within then 0.
    else
      (* One step at least: the last of the way back is not rounded away. *)
      let steps = Float.round (back /. turn_step_deg) in
      turn_step_deg *. if steps = 0. then Float.copy_sign 1. back else steps

(* The turn that passes one Pokémon ahead by {!berth}. *)
let clear_of p =
  if p.ahead <= 0. then 0.
  else
    let t =
      {
        (start ~length:Float.infinity) with
        tracks =
          [
            {
              along = p.ahead;
              across = p.side;
              hits = 2;
              unseen_ms = 0.;
              moving = (0., 0.);
              was = (p.ahead, p.side);
              timed = false;
              was_ms = 0.;
            };
          ];
      }
    in
    steer t

let back_turn_deg = 20.
let back_ms t = Float.abs t.off_line /. sin (radians back_turn_deg) *. ms_per_s
let progress ~deg ~ms = ms *. cos (radians deg)

let moved t ~dt_ms ~deg =
  let a = radians deg and s = dt_ms /. ms_per_s in
  let t =
    {
      t with
      gone = t.gone +. (cos a *. s);
      off_line = t.off_line +. (sin a *. s);
      held = deg;
    }
  in
  { t with tracks = List.filter (keep t) (List.map (drift ~dt_ms) t.tracks) }

let along ~stick:(x, y) p =
  let a = Float.atan2 x y in
  {
    ahead = (p.ahead *. cos a) +. (p.side *. sin a);
    side = (p.side *. cos a) -. (p.ahead *. sin a);
  }

let turned deg (x, y) =
  let a = radians deg in
  ((x *. cos a) +. (y *. sin a), (y *. cos a) -. (x *. sin a))
