let settle_ms = 300

let press ~x ~hold_ms =
  match Wire.stick x 0. with
  | Error detail -> Error (Engine_run.Failure.cause "turn_camera" detail)
  | Ok right_stick ->
      Ok (Wire.press ~right_stick ~hold_ms ~cooldown_ms:settle_ms [])
