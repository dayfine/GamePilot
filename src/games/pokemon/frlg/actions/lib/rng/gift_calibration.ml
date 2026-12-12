module RC = Frlg_rng.Rolling_calibrator

type t = {
  calibrator : RC.t;
  boot_offset_ms : int;
  ingame_offset : int;
  csf_offset : float;
}

let parity_csf ~frame_model ~ingame_offset =
  match Wild_rng_plan.find_frame_model frame_model with
  | Some m -> Wild_rng_plan.parity_csf_offset ~ingame_offset m
  | None -> 0.0

let start ?persistence ~frame_model ~boot_offset_ms ~ingame_offset () =
  let calibrator =
    Rng_miss_calibration.carried_calibrator persistence
      ~used_boot_offset_ms:boot_offset_ms ~used_ingame_offset:ingame_offset
  in
  let csf_offset =
    match Rng_miss_calibration.saved_csf persistence with
    | Some csf -> csf
    | None -> parity_csf ~frame_model ~ingame_offset
  in
  { calibrator; boot_offset_ms; ingame_offset; csf_offset }

let boot_offset_ms t = t.boot_offset_ms

let attempt_boot_offset_ms t =
  Rng_miss_calibration.attempt_boot_offset_ms t.calibrator t.boot_offset_ms

let ingame_offset t = t.ingame_offset
let csf_offset t = t.csf_offset

let record ~log ~label ~species ~target ?persistence ?(max_rare_candies = 0)
    ?(slot = 0) t obs =
  let candies =
    Rng_candy_refinement.live ~log ~species ~max_rare_candies ~slot
  in
  let correction =
    Rng_miss_calibration.rolling ~calibrator:t.calibrator
      ~used_boot_offset_ms:t.boot_offset_ms ~used_ingame_offset:t.ingame_offset
      ~used_csf_offset:t.csf_offset
  in
  match
    Rng_candy_refinement.calibrate ~log ~label ~species ~encounter:Method1
      ~target ?persistence ?candies correction obs
  with
  | calibrator, None -> { t with calibrator }
  | calibrator, Some (est : RC.estimate) ->
      {
        calibrator;
        boot_offset_ms = est.boot_offset_ms;
        ingame_offset = est.ingame_offset;
        csf_offset = est.csf_offset;
      }
