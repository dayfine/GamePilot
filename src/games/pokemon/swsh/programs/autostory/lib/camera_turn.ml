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

let signed_deg heading_deg =
  Float.rem (heading_deg +. half_turn_deg +. full_turn_deg) full_turn_deg
  -. half_turn_deg

let back_from_heading heading_deg =
  let signed = signed_deg heading_deg in
  let hold_ms = Float.to_int (Float.abs signed *. ms_per_deg) in
  let x = if signed > 0. then -1. else 1. in
  if hold_ms <= 0 then None
  else
    Option.map
      (fun press -> (signed, Ok press))
      (Result.to_option (press ~x ~y:0. ~hold_ms))
