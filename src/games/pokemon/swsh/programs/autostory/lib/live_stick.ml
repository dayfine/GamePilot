let tilt ~code ~release_ms heading hold_ms =
  match
    Switch.Stick_tilt.tilt ~degrees:heading ~duration_ms:hold_ms ~release_ms ()
  with
  | Ok cmd ->
      ignore (Effects.submit [ cmd ]);
      Ok ()
  | Error detail -> Error (Engine_run.Failure.cause code detail)
