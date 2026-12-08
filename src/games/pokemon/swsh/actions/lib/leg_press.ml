let camera_at camera leg_index =
  Option.value ~default:(0., 0.) (List.nth_opt camera leg_index)

let press ~camera ~leg_index ~degrees duration_ms =
  let right =
    match camera_at camera leg_index with
    | 0., 0. -> Ok None
    | x, y -> Result.map Option.some (Wire.stick x y)
  in
  Result.bind right (fun right_stick ->
      Switch.Stick_tilt.tilt ?right_stick ~degrees ~duration_ms ~release_ms:0 ())
  |> Result.map_error (Engine_run.Failure.cause ~repeats:true "walk_stick")
