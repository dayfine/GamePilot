open Catch_state

let uses slot move (state : t) m = slot = state.active_slot && move = m

let status_setter (setter : role_config option) state m =
  match setter with Some r -> uses r.slot r.move_slot state m | None -> false

let lasting_status policy state m =
  match (policy.status_setter, policy.lasting_status_move) with
  | Some r, Some lasting -> uses r.slot lasting state m
  | _ -> false

let status policy state m =
  status_setter policy.status_setter state m
  || status_setter policy.fallback_status_setter state m
  || lasting_status policy state m

let wall_heal policy state m =
  match policy.wall with
  | Some { slot; heal_move_slot = Some heal; _ } -> uses slot heal state m
  | Some _ | None -> false

let setup policy state m =
  match policy.setup with
  | Some su -> uses su.slot su.move_slot state m
  | None -> false

let chip_plan policy state m =
  match policy.chip_plan with
  | Some plan ->
      List.exists
        (fun (c : Chip_plan.move) -> uses c.slot c.move_slot state m)
        plan.moves
  | None -> false

let chip policy state m =
  chip_plan policy state m
  || (match policy.false_swiper with
     | Some fs -> uses fs.slot fs.move_slot state m
     | None -> false)
  ||
  match policy.heavy_chipper with
  | Some hc -> uses hc.slot hc.move_slot state m
  | None -> false
