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

let ground_position s =
  let u, v = Sv_readers.Meadow_pokemon.feet s in
  let slope = (v -. centre_y) /. focal_px in
  let dip = sin pitch +. (slope *. cos pitch) in
  if dip <= min_dip then None
  else
    let from_camera = height *. (cos pitch -. (slope *. sin pitch)) /. dip in
    let depth = (from_camera *. cos pitch) +. (height *. sin pitch) in
    Some
      {
        ahead = from_camera -. behind;
        side = (u -. centre_x) *. depth /. focal_px;
      }

type t = { off_line : float; away : float; calm_ms : float }

let on_line = { off_line = 0.; away = 0.; calm_ms = 0. }
let off_line t = t.off_line
let berth = 2.0

(* Pokémon farther than this are passed by choosing the line, not by a turn. *)
let reach = 7.

(* Nearer than this is the player's own party walking beside them, or a
   Pokémon too close to turn from. *)
let too_near = 1.0
let turn_step_deg = 10.
let max_turn_steps = 6
let back_turn_deg = 20.
let on_line_within = 0.05
let ms_per_s = 1000.

(* How close the path turned by [deg] comes to a Pokémon, within [reach]. *)
let miss deg p =
  let a = radians deg in
  let along = (p.ahead *. cos a) +. (p.side *. sin a) in
  let across = (p.side *. cos a) -. (p.ahead *. sin a) in
  if along <= 0. then Float.hypot p.ahead p.side
  else if along > reach then Float.infinity
  else Float.abs across

let clear pokemon deg = List.for_all (fun p -> miss deg p >= berth) pokemon

let nearest pokemon =
  List.fold_left
    (fun best p ->
      match best with
      | Some b when Float.hypot b.ahead b.side <= Float.hypot p.ahead p.side ->
          best
      | _ -> Some p)
    None pokemon

(* The smallest clear turn among those [allowed], on one of [sides], the
   earlier side first at each size. *)
let smallest_clear ~sides ~allowed pokemon =
  let rec search step =
    if step > max_turn_steps then None
    else
      let deg = turn_step_deg *. float_of_int step in
      let ok side = allowed (side *. deg) && clear pokemon (side *. deg) in
      match List.find_opt ok sides with
      | Some side -> Some (side *. deg)
      | None -> search (step + 1)
  in
  search 1

(* That turn, trying [first]'s side first; the widest allowed turn when none
   is clear. *)
let turn_toward ~first ~allowed pokemon =
  let widest = turn_step_deg *. float_of_int max_turn_steps in
  match smallest_clear ~sides:[ first; -.first ] ~allowed pokemon with
  | Some deg -> deg
  | None ->
      if allowed (first *. widest) then first *. widest else -.first *. widest

let away_side pokemon =
  match nearest pokemon with Some p when p.side < 0. -> 1. | _ -> -1.

let turn_away pokemon =
  turn_toward ~first:(away_side pokemon) ~allowed:(fun _ -> true) pokemon

let clear_of p = if p.ahead <= 0. || clear [ p ] 0. then 0. else turn_away [ p ]

let turn_back t =
  if Float.abs t.off_line <= on_line_within then 0.
  else if t.off_line > 0. then -.back_turn_deg
  else back_turn_deg

(* A sighting comes and goes from frame to frame: a turn away is held this
   long after the last frame that asked for one, and a new one keeps its side. *)
let hold_ms = 1000.

(* A detour this far off the line turns no farther from it: the walk's place
   is known only along its line. *)
let max_off = 3.
let in_view pokemon = List.filter (fun p -> p.ahead > too_near) pokemon
let holding t = t.away <> 0. && t.calm_ms < hold_ms

(* A held turn's side is kept, at its widest when no turn to that side is
   clear: sightings on both sides (the friends running alongside) do not flip
   the walk from one side to the other. The side changes once the hold is over
   or the walk is as far off its line as it may go. *)
let away t in_view =
  let allowed deg = Float.abs t.off_line < max_off || deg *. t.off_line <= 0. in
  let side = Float.copy_sign 1. t.away in
  let widest = side *. turn_step_deg *. float_of_int max_turn_steps in
  if holding t && allowed widest then
    Option.value ~default:widest
      (smallest_clear ~sides:[ side ] ~allowed in_view)
  else turn_toward ~first:(away_side in_view) ~allowed in_view

let seen t pokemon =
  let in_view = in_view pokemon in
  if clear in_view 0. then t else { t with away = away t in_view; calm_ms = 0. }

let turn t pokemon =
  let in_view = in_view pokemon in
  if not (clear in_view 0.) then away t in_view
  else if holding t && clear in_view t.away then t.away
  else
    let back = turn_back t in
    if clear in_view back then back else 0.

let back_ms t = Float.abs t.off_line /. sin (radians back_turn_deg) *. ms_per_s
let progress ~deg ~ms = ms *. cos (radians deg)

let moved t ~dt_ms ~deg =
  {
    t with
    off_line = t.off_line +. (sin (radians deg) *. dt_ms /. ms_per_s);
    calm_ms = t.calm_ms +. dt_ms;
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
