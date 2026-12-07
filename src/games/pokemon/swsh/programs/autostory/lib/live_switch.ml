let timeout_ms = 15_000
let tilt_release_ms = 300

let tilt heading hold_ms =
  match
    Switch.Stick_tilt.tilt ~degrees:heading ~duration_ms:hold_ms
      ~release_ms:tilt_release_ms ()
  with
  | Ok cmd ->
      ignore (Effects.submit [ cmd ]);
      Ok ()
  | Error detail -> Error (Engine_run.Failure.cause "switch_step" detail)

let action mash _ args =
  match Gym_switch.sweep_of_args args with
  | Error msg -> Error (Engine_run.Failure.cause ~repeats:true "bad_args" msg)
  | Ok sweep -> Gym_switch.press { mash; tilt } sweep ~timeout_ms
