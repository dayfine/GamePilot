let mash button ~duration_ms ~stop =
  if duration_ms <= 0 then Error "prompt mash duration must be positive"
  else
    let presses = Switch.Switch_presses.mash_presses button duration_ms in
    match Effects.race presses ~stop with
    | Stopped _ -> Ok ()
    | Finished _ ->
        Error (Printf.sprintf "prompt did not appear within %d ms" duration_ms)
