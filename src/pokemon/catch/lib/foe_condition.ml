open Catch_state

type foe_hp = High | Low
type foe_status = No_status | Statused
type t = { hp : foe_hp; status : foe_status }

let describe t =
  Printf.sprintf "foe HP %s, %s"
    (match t.hp with High -> "high" | Low -> "low")
    (match t.status with No_status -> "no status" | Statused -> "statused")

(* The foe's HP bar turns red at a fifth of its HP. *)
let red_zone = 0.20

let in_red state =
  match state.foe_hp_ratio with Some r -> r <= red_zone | None -> false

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

(* A move the policy has no role for is never allowed. A status move on a
   statused foe wastes a turn; once its HP is low, any damage (False Swipe
   included) only wastes turns or risks a faint. *)
let allows_move policy state t m =
  Role_moves.wall_heal policy state m
  || (t.status = No_status && Role_moves.status policy state m)
  || t.hp = High
     && (Role_moves.chip policy state m || Role_moves.setup policy state m)

let allows policy state t = function
  | Pause_for_user _ | Throw_ball _ | Heal_active | Use_medicine _ | Switch_to _
    ->
      true
  | Use_move m -> allows_move policy state t m
