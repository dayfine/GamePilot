module Walk = Sv_rules.Walk_args

type tap = { side : float; up : float; ms : int }
type follow = { landmark : Camera_aim.landmark; rate : Camera_aim.tap_rate }

let top_pitch_ms = 1500
let to_top_pitch = { side = 0.; up = -1.; ms = top_pitch_ms }

(* The walk runs on while the camera tilts back down to the ~20%-horizon
   angled-down view (not full 90-deg top-down): standing by the Pokémon just
   fled from is a second battle, and 90-deg top-down blinds forward sight. *)
let after_battle_pitch = { to_top_pitch with ms = 260 }

(* The camera keeps swinging after a tap, and the frames lag. *)
let tap_settle_ms = 350.

let toward (f : follow) off =
  let right = if f.rate.right_moves_scene_left then off > 0 else off < 0 in
  {
    side = (if right then 1. else -1.);
    up = 0.;
    ms = Camera_aim.tap_ms f.rate (abs off);
  }

let tap_for (f : follow) sightings =
  let l = f.landmark in
  match Camera_aim.best l.matcher sightings with
  | Some s when Camera_aim.is_landmark l.matcher s.score ->
      let off = Camera_aim.aim_x s - l.target_x in
      if abs off <= l.tolerance_px then None else Some (toward f off)
  | _ -> None

let rec with_tap (tap : tap) = function
  | [] -> []
  | moves when tap.ms <= 0 -> moves
  | (m : Walk.stick_move) :: rest when m.hold_ms <= tap.ms ->
      { m with right_stick = (tap.side, tap.up) }
      :: with_tap { tap with ms = tap.ms - m.hold_ms } rest
  | m :: rest ->
      { m with right_stick = (tap.side, tap.up); hold_ms = tap.ms }
      :: { m with hold_ms = m.hold_ms - tap.ms }
      :: rest

let rec camera_lead_ms = function
  | (m : Walk.stick_move) :: rest when m.right_stick <> (0., 0.) ->
      m.hold_ms + camera_lead_ms rest
  | _ -> 0

let swing_end ~at moves =
  match camera_lead_ms moves with
  | 0 -> at
  | ms -> at +. float_of_int ms +. tap_settle_ms

let tap_end ~at = function
  | Some t -> at +. float_of_int t.ms +. tap_settle_ms
  | None -> at

let text t =
  Printf.sprintf "camera %s %d ms"
    (if t.up <> 0. then "to the top pitch"
     else if t.side > 0. then "right"
     else "left")
    t.ms
