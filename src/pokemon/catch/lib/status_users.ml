open Catch_state

let needs_status state =
  match state.foe_status with
  | Some status -> not (is_statused status)
  | None -> false

let status_move_pp = 15

let out_of_tries policy misses =
  match policy.status_tries with Some n -> misses >= n | None -> false

(* Each configured status user in the order tried, with its uses and
   consecutive misses so far. *)
let setters policy state =
  List.filter_map
    (fun (setter, uses, misses) ->
      Option.map (fun (ss : role_config) -> (ss, uses, misses)) setter)
    [
      (policy.status_setter, state.status_uses_done, state.status_misses);
      ( policy.fallback_status_setter,
        state.fallback_status_uses_done,
        state.fallback_status_misses );
    ]

(* Given up whatever its HP: its move is used up or does not land. *)
let spent policy state ((ss : role_config), uses, misses) =
  move_out state ss.slot ss.move_slot
  || uses >= status_move_pp || out_of_tries policy misses

let faints_on_switch_in state (ss : role_config) =
  Member_hits.moves_left state ss.slot = Some 0

let live policy state =
  List.find_map
    (fun (((ss : role_config), _, _) as setter) ->
      if
        is_fainted state ss.slot || spent policy state setter
        || faints_on_switch_in state ss
      then None
      else Some ss)
    (setters policy state)

let fainted_but_able policy state =
  List.filter_map
    (fun (((ss : role_config), _, _) as setter) ->
      if is_fainted state ss.slot && not (spent policy state setter) then
        Some ss
      else None)
    (setters policy state)

let nearly_out state slot =
  match Member_hits.moves_left state slot with
  | Some n -> n <= Member_hits.few_moves
  | None -> false

(* The main status user's lasting move, once it is nearly out. *)
let move_for policy state (ss : role_config) =
  match (policy.status_setter, policy.lasting_status_move) with
  | Some main, Some lasting
    when main.slot = ss.slot
         && main.move_slot = ss.move_slot
         && (not (move_out state ss.slot lasting))
         && nearly_out state ss.slot ->
      lasting
  | _ -> ss.move_slot

let use policy state (ss : role_config) =
  if state.active_slot = ss.slot then Use_move (move_for policy state ss)
  else Switch_to ss.slot
