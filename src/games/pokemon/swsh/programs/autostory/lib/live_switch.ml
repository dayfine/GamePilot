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

let press_switch mash _ args =
  match Gym_switch.sweep_of_args args with
  | Error msg -> Error (Engine_run.Failure.cause ~repeats:true "bad_args" msg)
  | Ok sweep -> Gym_switch.press { mash; tilt } sweep ~timeout_ms

(* A door's opening runs longer than a talk's wait for a dialog. *)
let door_open_timeout_ms = 10_000
let door_mash_timeout_ms = 300_000

let open_door mash _ _ =
  Mash_control.talk ~open_timeout_ms:door_open_timeout_ms mash
    ~timeout_ms:door_mash_timeout_ms

let actions mash =
  [ ("press_switch", press_switch mash); ("open_door", open_door mash) ]
