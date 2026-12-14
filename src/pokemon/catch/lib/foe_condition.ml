(* Neither fact implies an order: a plan may status first or chip first, and
   a foe that heals or loses its status moves back. Poison or burn takes 1/8 of
   the foe's HP each turn in Gen 3 (more each turn for Toxic), so chipping
   cannot hold an HP floor: the foe gets balls at any HP. A foe with a major
   status cannot be put to sleep or paralysed either (one at a time). The fork
   has no catch policy; its FRLG AutoStory battle reads poison on the player's
   side only. *)

open Catch_state

type foe_hp = High | Low
type foe_status = No_status | Statused | Hurt_each_turn
type t = { hp : foe_hp; status : foe_status }

let describe t =
  Printf.sprintf "foe HP %s, %s"
    (match t.hp with High -> "high" | Low -> "low")
    (match t.status with
    | No_status -> "no status"
    | Statused -> "statused"
    | Hurt_each_turn -> "hurt each turn")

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
  | Some Other_status -> Hurt_each_turn
  | Some (Asleep | Paralyzed) | None -> Statused

let of_state policy state =
  { hp = hp_of policy state; status = status_of state }

(* A move the policy has no role for is never allowed. A status move on a
   statused foe wastes a turn; once its HP is low, any damage (False Swipe
   included) only wastes turns or risks a faint, as it does while poison or
   burn takes the foe's HP down each turn. *)
let allows_move policy state t m =
  Role_moves.wall_heal policy state m
  || (t.status = No_status && Role_moves.status policy state m)
  || t.hp = High && t.status <> Hurt_each_turn
     && (Role_moves.chip policy state m || Role_moves.setup policy state m)

let allows policy state t = function
  | Pause_for_user _ | Throw_ball _ | Heal_active | Use_medicine _ | Revive _
  | Use_battle_item _ | Switch_to _ | Run_away ->
      true
  | Use_move m -> allows_move policy state t m
