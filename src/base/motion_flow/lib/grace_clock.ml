let zero = 0.0

type t = {
  grace_ms : float;
  start_t_ms : float option;
  prev_t_ms : float option;
}

type tick = Grace | Elapsed of float

let create ~grace_ms = { grace_ms; start_t_ms = None; prev_t_ms = None }
let reset t = { t with start_t_ms = None; prev_t_ms = None }

(* Clamps the interval start to the end of the grace period so time spent in
   grace never leaks into the post-grace window on the first active frame. *)
let elapsed_after_grace ~start_t ~prev_t ~grace_ms ~t_ms =
  let grace_end = start_t +. grace_ms in
  let effective_prev = Float.max prev_t grace_end in
  Float.max zero (t_ms -. effective_prev)

(* Time is the frame clock, not the sum of probe [dt_ms]: it also counts
   frames skipped by [min_dt_ms] and frozen frames the client deduplicated. *)
let step t ~t_ms =
  let start_t = Option.value t.start_t_ms ~default:t_ms in
  let prev_t = Option.value t.prev_t_ms ~default:t_ms in
  let next = { t with start_t_ms = Some start_t; prev_t_ms = Some t_ms } in
  if t_ms -. start_t < t.grace_ms then (next, Grace)
  else
    let dt_ms =
      elapsed_after_grace ~start_t ~prev_t ~grace_ms:t.grace_ms ~t_ms
    in
    (next, Elapsed dt_ms)
