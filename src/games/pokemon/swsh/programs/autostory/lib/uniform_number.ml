module Failure = Engine_run.Failure

type game_steps = {
  ok_lit : unit -> bool;
  submit : Wire.command list -> unit;
  now : unit -> float;
  log : string -> unit;
}

let hold_ms = 100
let a_wait_ms = 600
let plus_wait_ms = 1_500

let press steps button wait =
  steps.submit [ Wire.press ~hold_ms ~cooldown_ms:wait [ button ] ]

let run steps ~timeout_ms =
  let deadline = steps.now () +. float_of_int timeout_ms in
  let rec go () =
    if steps.ok_lit () then (
      press steps Wire.Plus plus_wait_ms;
      steps.log "SwSh uniform number: typed a 1, accepted with +.";
      Ok ())
    else if steps.now () >= deadline then
      Error
        (Failure.cause "keypad_not_seen"
           "the uniform number keypad's OK never lit")
    else (
      press steps Wire.A a_wait_ms;
      go ())
  in
  go ()
