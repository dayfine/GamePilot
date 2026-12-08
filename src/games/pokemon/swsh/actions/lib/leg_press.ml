let press ~degrees duration_ms =
  Switch.Stick_tilt.tilt ~degrees ~duration_ms ~release_ms:0 ()
  |> Result.map_error (Engine_run.Failure.cause ~repeats:true "walk_stick")
