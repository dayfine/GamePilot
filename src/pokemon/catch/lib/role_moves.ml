open Catch_state

let uses slot move (state : t) m = slot = state.active_slot && move = m

let status_setter (setter : role_config option) state m =
  match setter with Some r -> uses r.slot r.move_slot state m | None -> false

let status policy state m =
  status_setter policy.status_setter state m
  || status_setter policy.fallback_status_setter state m

let wall_heal policy state m =
  match policy.wall with
  | Some { slot; heal_move_slot = Some heal; _ } -> uses slot heal state m
  | Some _ | None -> false

let setup policy state m =
  match policy.setup with
  | Some su -> uses su.slot su.move_slot state m
  | None -> false

let chip policy state m =
  (match policy.false_swiper with
  | Some fs -> uses fs.slot fs.move_slot state m
  | None -> false)
  ||
  match policy.heavy_chipper with
  | Some hc -> uses hc.slot hc.move_slot state m
  | None -> false
