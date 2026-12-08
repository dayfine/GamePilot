let settle_ms = 300

let press ~x ~y ~hold_ms =
  match Wire.stick x y with
  | Error detail -> Error (Engine_run.Failure.cause "turn_camera" detail)
  | Ok right_stick ->
      Ok (Wire.press ~right_stick ~hold_ms ~cooldown_ms:settle_ms [])

(* A full turn takes about 3.9 s of the right stick held all the way. *)
let ms_per_deg = 10.8
let half_turn_deg = 180.
let full_turn_deg = 360.

let hold_ms_of_deg deg =
  Float.to_int (Float.round (Float.abs deg *. ms_per_deg))

let stick_x_toward deg = if deg > 0. then 1. else -1.

let turn ~deg =
  let deg = float_of_int deg in
  press ~x:(stick_x_toward deg) ~y:0. ~hold_ms:(hold_ms_of_deg deg)

let signed_deg heading_deg =
  Float.rem (heading_deg +. half_turn_deg +. full_turn_deg) full_turn_deg
  -. half_turn_deg

type turn_back = { signed_deg : float; x : float; hold_ms : int }

let back_from_heading heading_deg =
  let signed_deg = signed_deg heading_deg in
  let hold_ms = hold_ms_of_deg signed_deg in
  let x = stick_x_toward (-.signed_deg) in
  if hold_ms <= 0 then None else Some { signed_deg; x; hold_ms }
