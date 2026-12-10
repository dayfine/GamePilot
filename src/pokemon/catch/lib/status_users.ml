open Catch_state

let needs_status state =
  match state.foe_status with
  | Some status -> not (is_statused status)
  | None -> false

let status_move_pp = 15
let max_status_misses = 6

let out_of_tries policy misses =
  misses >= Option.value ~default:max_status_misses policy.status_tries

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

let max_status_blocks = 4

(* Given up whatever its HP: its move is used up, does not land, or the foe
   blocks it each time it comes back in. *)
let spent policy state ((ss : role_config), uses, misses) =
  move_out state ss.slot ss.move_slot
  || uses >= status_move_pp || out_of_tries policy misses
  || state.status_blocks >= max_status_blocks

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

(* Who goes in so the status user's block clears: the wall, else the False
   Swiper, else the first send-in; never the member on the field, a fainted
   one, or one sure to faint on its switch-in. *)
let relief policy state =
  let wall = Option.map (fun (w : wall_config) -> w.slot) policy.wall in
  let swiper =
    Option.map (fun (fs : false_swipe_config) -> fs.slot) policy.false_swiper
  in
  let can_go_in slot =
    slot <> state.active_slot
    && (not (is_fainted state slot))
    && Member_hits.moves_left state slot <> Some 0
  in
  List.find_opt can_go_in
    (List.filter_map Fun.id [ wall; swiper ] @ policy.send_in_order)

(* Taunt (and Disable, Torment) ends on a switch out in Gen 3: the blocked
   status user goes out to [relief] and comes back for another try. With no
   one to go in, the move itself: a block costs no turn, and
   [max_status_blocks] bounds the tries. *)
let use policy state (ss : role_config) =
  if state.active_slot <> ss.slot then Switch_to ss.slot
  else
    let move = move_for policy state ss in
    match (move_blocked state ss.slot move, relief policy state) with
    | true, Some slot -> Switch_to slot
    | true, None | false, _ -> Use_move move

(* Why a configured status user is given up, for the log. *)
let why_given_up policy state (((ss : role_config), uses, misses) as setter) =
  if is_fainted state ss.slot then
    Printf.sprintf "slot %d fainted or cannot come in" ss.slot
  else if move_out state ss.slot ss.move_slot then
    Printf.sprintf "slot %d's move %d is out (no PP, or it hurt the foe)"
      ss.slot ss.move_slot
  else if out_of_tries policy misses then
    Printf.sprintf "slot %d's move %d missed %d times in a row" ss.slot
      ss.move_slot misses
  else if uses >= status_move_pp then
    Printf.sprintf "slot %d's move %d is out of PP" ss.slot ss.move_slot
  else if spent policy state setter then
    Printf.sprintf "slot %d was blocked %d times" ss.slot state.status_blocks
  else Printf.sprintf "slot %d would faint on its switch-in" ss.slot

let given_up policy state =
  match (setters policy state, live policy state) with
  | [], _ | _, Some _ -> None
  | setters, None ->
      Some (String.concat "; " (List.map (why_given_up policy state) setters))
