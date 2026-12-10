open Catch_state

let members_left policy state =
  List.sort_uniq compare (state.active_slot :: policy.send_in_order)
  |> List.filter (fun slot -> not (List.mem slot state.fainted))
  |> List.length

let ball_phase policy state ~status_due =
  let condition = Foe_condition.of_state policy state in
  condition.status = Hurt_each_turn
  || (condition.hp = Low && (condition.status = Statused || not status_due))

let holds_heals policy state ~status_due =
  match policy.heal_reserve with
  | Some reserve ->
      ball_phase policy state ~status_due && members_left policy state > reserve
  | None -> false
