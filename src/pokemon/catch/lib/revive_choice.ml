open Catch_state

let max_revive = "Max Revive"
let full_hp = 1.0
let revive_hp = 0.5
let revived_hp_ratio item = if item = max_revive then full_hp else revive_hp

let next_revive policy state =
  List.find_opt
    (fun name ->
      Option.value ~default:0 (List.assoc_opt name state.medicines_left) > 0)
    policy.revives

(* Worth an item and a turn only if it can move once it is switched in. *)
let worth_reviving state item slot =
  is_fainted state slot
  &&
  match Member_hits.moves_left_at state ~slot ~hp:(revived_hp_ratio item) with
  | Some 0 -> false
  | Some _ | None -> true

let status_users_needed policy state =
  if Status_users.needs_status state && Status_users.live policy state = None
  then
    List.map
      (fun (ss : role_config) -> ss.slot)
      (Status_users.fainted_but_able policy state)
  else []

let swiper_needed policy state =
  match (policy.false_swiper, state.foe_hp_ratio) with
  | Some fs, Some ratio
    when ratio > Foe_condition.hp_threshold policy state
         && not (move_out state fs.slot fs.move_slot) ->
      [ fs.slot ]
  | _ -> []

let command policy state =
  Option.bind (next_revive policy state) (fun item ->
      List.find_opt
        (worth_reviving state item)
        (status_users_needed policy state @ swiper_needed policy state)
      |> Option.map (fun slot -> Revive { item; slot }))
