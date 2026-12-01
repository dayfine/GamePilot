type 'screen game_steps = {
  read_screen : unit -> 'screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
}

let poll_ms = 250
let press_hold_ms = 80
let wait steps ms = steps.submit [ Wire.Wait { wait_ms = ms } ]

let press steps button release_ms =
  steps.submit
    [ Wire.press ~hold_ms:press_hold_ms ~cooldown_ms:release_ms [ button ] ]

let wait_for steps ~timeout_ms check =
  let deadline = steps.now () +. float_of_int timeout_ms in
  let rec go () =
    if check (steps.read_screen ()) then true
    else if steps.now () >= deadline then false
    else (
      wait steps poll_ms;
      go ())
  in
  go ()

let first_move ~from:(c0, r0) ~to_:(c1, r1) =
  if c1 > c0 then Some Wire.Right
  else if c1 < c0 then Some Wire.Left
  else if r1 > r0 then Some Wire.Down
  else if r1 < r0 then Some Wire.Up
  else None
