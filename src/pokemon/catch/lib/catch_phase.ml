open Catch_state

type foe_hp = High | Low
type foe_status = No_status | Statused
type t = { hp : foe_hp; status : foe_status }

let describe t =
  Printf.sprintf "foe HP %s, %s"
    (match t.hp with High -> "high" | Low -> "low")
    (match t.status with No_status -> "no status" | Statused -> "statused")

let hp_threshold policy state =
  if state.balls_thrown > 0 then policy.foe_hp_rechip else policy.foe_hp_target

(* An unread HP counts as low: nothing chips what it cannot see. *)
let hp_of policy state =
  match state.foe_hp_ratio with
  | Some ratio when ratio > hp_threshold policy state -> High
  | Some _ | None -> Low

(* An unread status counts as statused: no status move on a guess. *)
let status_of state =
  match state.foe_status with
  | Some Healthy -> No_status
  | Some (Asleep | Paralyzed | Other_status) | None -> Statused

let of_state policy state =
  { hp = hp_of policy state; status = status_of state }

let uses slot move state m = slot = state.active_slot && move = m

let is_wall_heal policy state m =
  match policy.wall with
  | Some w -> (
      match w.heal_move_slot with
      | Some heal -> uses w.slot heal state m
      | None -> false)
  | None -> false

let is_status_move policy state m =
  List.exists
    (function
      | Some (r : role_config) -> uses r.slot r.move_slot state m
      | None -> false)
    [ policy.status_setter; policy.fallback_status_setter ]

let is_chip_move policy state m =
  (match policy.false_swiper with
  | Some fs -> uses fs.slot fs.move_slot state m
  | None -> false)
  ||
  match policy.heavy_chipper with
  | Some hc -> uses hc.slot hc.move_slot state m
  | None -> false

let is_setup_move policy state m =
  match policy.setup with
  | Some su -> uses su.slot su.move_slot state m
  | None -> false

(* A move the policy has no role for is never allowed. *)
let allows_move policy state t m =
  is_wall_heal policy state m
  || (t.status = No_status && is_status_move policy state m)
  || t.hp = High
     && (is_chip_move policy state m || is_setup_move policy state m)

let allows policy state t = function
  | Pause_for_user _ | Throw_ball _ | Heal_active | Use_medicine _ | Switch_to _
    ->
      true
  | Use_move m -> allows_move policy state t m
