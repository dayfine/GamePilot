module Path = Sv_nav.Recorded_path

type worked_out = { asked_ms : float; start_ms : float }
type t = { at : Path.point; turned : float }

let as_worked_out = { at = (0., 0.); turned = 0. }
let radians = Overworld_camera.radians

(* Up to [asked_ms] both have run the same sticks. *)
let really ~yaw sent { asked_ms; start_ms } ~begin_ms =
  let after sent ~to_ms =
    let moves = Sent_sticks.between sent ~from_ms:asked_ms ~to_ms in
    let turned = Path.camera_turn ~yaw moves ~from_ms:0. ~to_ms:infinity in
    (Path.end_point (Path.of_moves ~yaw moves), turned)
  in
  let (x, y), camera = after sent ~to_ms:begin_ms
  and (x', y'), camera' =
    after (Sent_sticks.asked_by sent asked_ms) ~to_ms:start_ms
  in
  let c = cos (radians camera') and s = sin (radians camera') in
  let dx = x -. x' and dy = y -. y' in
  {
    at = ((dx *. c) +. (dy *. s), (dy *. c) -. (dx *. s));
    turned = camera -. camera';
  }

let half_turn_deg = 180.
let degrees (x, y) = Float.atan2 x y *. half_turn_deg /. Float.pi
let change_of_line ~before ~after = Path.wrap (degrees before -. degrees after)
