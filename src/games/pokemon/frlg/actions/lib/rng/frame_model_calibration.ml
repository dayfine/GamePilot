module R = Frlg_rng

let parity_csf_offset ~ingame_offset (m : R.Rng_timings.frame_model) =
  if m.ingame_advances_per_frame > 1.0 then float_of_int (ingame_offset land 1)
  else 0.0

let calibrated_model ~boot_offset_ms ~ingame_offset ?csf_offset
    (m : R.Rng_timings.frame_model) =
  let csf_offset =
    Option.value csf_offset ~default:(parity_csf_offset ~ingame_offset m)
  in
  let fixed_seed_offset_ms = m.fixed_seed_offset_ms + boot_offset_ms in
  let ingame_offset = float_of_int ingame_offset -. csf_offset in
  ( { m with fixed_seed_offset_ms },
    { R.Rng_timings.no_calibrations with csf_offset; ingame_offset } )
