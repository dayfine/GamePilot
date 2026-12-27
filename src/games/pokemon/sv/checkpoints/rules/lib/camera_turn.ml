let deg_per_ms = 0.088

type short_tap = { under_ms : float; lost_ms : float }

let short_tap = { under_ms = 100.; lost_ms = 15. }

let turned_ms hold_ms =
  if hold_ms < short_tap.under_ms then
    Float.max 0. (hold_ms -. short_tap.lost_ms)
  else hold_ms
