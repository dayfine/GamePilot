open Catch_state

type t = Weaken | Status | Throw

let describe = function
  | Weaken -> "weaken"
  | Status -> "status"
  | Throw -> "throw"

let is_fainted state slot = List.mem slot state.fainted

let hp_threshold policy state =
  if state.balls_thrown > 0 then policy.foe_hp_rechip else policy.foe_hp_target

let swiper_can_chip policy state ratio =
  match policy.false_swiper with
  | Some fs ->
      (not (is_fainted state fs.slot)) && ratio > hp_threshold policy state
  | None -> false

let chipper_can_chip policy state ratio =
  match policy.heavy_chipper with
  | Some hc ->
      state.balls_thrown = 0 && ratio > hc.foe_hp_floor
      && not (is_fainted state hc.slot)
  | None -> false

(* An unread foe HP counts as low: nothing can chip what it cannot see. *)
let can_weaken policy state =
  match state.foe_hp_ratio with
  | Some ratio ->
      swiper_can_chip policy state ratio || chipper_can_chip policy state ratio
  | None -> false

let wants_status policy state =
  policy.reapply_status
  && (policy.status_setter <> None || policy.fallback_status_setter <> None)
  && state.foe_status = Some Healthy

let of_state policy state =
  if can_weaken policy state then Weaken
  else if wants_status policy state then Status
  else Throw

let is_wall_heal policy state m =
  match policy.wall with
  | Some w -> w.slot = state.active_slot && w.heal_move_slot = Some m
  | None -> false

let is_status_move policy state m =
  List.exists
    (function
      | Some (r : role_config) -> r.slot = state.active_slot && r.move_slot = m
      | None -> false)
    [ policy.status_setter; policy.fallback_status_setter ]

let allows policy state phase = function
  | Pause_for_user _ | Throw_ball _ | Heal_active | Use_medicine _ | Switch_to _
    ->
      true
  | Use_move m -> (
      is_wall_heal policy state m
      ||
      match phase with
      | Weaken -> true
      | Status -> is_status_move policy state m
      | Throw -> false)
