module Flying_taxi = Swsh_actions.Flying_taxi

let cursor_settle_ms = 800
let land_timeout_ms = 60_000
let button_hold_ms = 100

let press button wait =
  ignore
    (Effects.submit
       [ Wire.press ~hold_ms:button_hold_ms ~cooldown_ms:wait [ button ] ])

let nudge heading hold_ms =
  match
    Switch.Stick_tilt.tilt ~degrees:heading ~duration_ms:hold_ms
      ~release_ms:cursor_settle_ms ()
  with
  | Ok cmd ->
      ignore (Effects.submit [ cmd ]);
      Ok ()
  | Error detail -> Error (Engine_run.Failure.cause "taxi_cursor" detail)

let game_steps ~log menu_steps mash_steps : Flying_taxi.game_steps =
  {
    open_menu = (fun () -> Menu_control.open_menu menu_steps);
    press;
    nudge;
    wait_for_landing =
      (fun () ->
        Mash_control.mash_until_overworld mash_steps ~b_after_a:false
          ~timeout_ms:land_timeout_ms);
    log;
  }

let action ~log menu_steps mash_steps _ args =
  match Flying_taxi.nudges_of_args args with
  | Error msg -> Error (Engine_run.Failure.cause ~repeats:true "bad_args" msg)
  | Ok nudges -> Flying_taxi.run (game_steps ~log menu_steps mash_steps) nudges
