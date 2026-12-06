let ms_per_s = 1000.

let tally ~sweeps ~steps ~pushes ~cleared ~elapsed_ms =
  Printf.sprintf
    "%d sweeps, %d steps (%d pushes), %d screens cleared, in %.1f s" sweeps
    steps pushes cleared (elapsed_ms /. ms_per_s)

let ignored ~step ~(at : Wooloo_push.point) ~still =
  Printf.sprintf
    "SwSh herd %d: the target at (%.0f, %.0f) has not moved in %d steps; \
     ignoring its spot for %d steps."
    step at.x at.y still Wooloo_progress.blacklist_steps

let quiet ~step ~stall_steps ~where =
  Printf.sprintf
    "SwSh herd %d: no progress in %d chase steps; walking on to the %s." step
    stall_steps where

let left_field ~step =
  Printf.sprintf
    "SwSh herd %d: the screen left the field (a dialog, fade or battle); \
     clearing it."
    step
