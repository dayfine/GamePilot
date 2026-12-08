module R = Shiny_encounter_reader
module T = Pokemon_shiny_timing.Shiny_timing

let default_timeout_ms = 30_000

let detect ~picture ?(timeout_ms = default_timeout_ms)
    ?(thresholds = R.default_thresholds) () =
  T.detect ~probes:(R.probes ~picture) ~timeout_ms ~init:R.init ~step:R.step
    ~is_finished:R.is_finished ~classify:(R.classify ~thresholds) ()
