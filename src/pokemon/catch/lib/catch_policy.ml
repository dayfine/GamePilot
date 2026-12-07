open Catch_state

let is_fainted state slot = List.mem slot state.fainted

(* A move the game refused for having no PP left (Catch_runner.Move_refused). *)
let move_out state slot move_slot = List.mem (slot, move_slot) state.moves_out

(* A role's Pokémon that cannot use its move: fainted, or the move out. *)
let role_lost state slot move_slot =
  is_fainted state slot || move_out state slot move_slot

let other_hp_floor policy active_slot =
  match (policy.heavy_chipper, policy.false_swiper, policy.wall) with
  | Some hc, _, _ when hc.slot = active_slot -> hc.hp_floor
  | _, Some fs, _ when fs.slot = active_slot -> fs.hp_floor
  | _, _, Some w when w.slot = active_slot -> w.hp_floor
  | _ -> 0.0

let active_hp_floor policy active_slot =
  let setter_on = function
    | Some (ss : role_config) when ss.slot = active_slot -> Some ss.hp_floor
    | Some _ | None -> None
  in
  match
    List.find_map setter_on
      [ policy.status_setter; policy.fallback_status_setter ]
  with
  | Some floor -> floor
  | None -> other_hp_floor policy active_slot

let use_or_switch ~active_slot ~target_slot ~move_slot =
  if active_slot = target_slot then Use_move move_slot
  else Switch_to target_slot

let needs_status state =
  match state.foe_status with
  | Some status -> not (is_statused status)
  | None -> false

let wall_heal_move_pp = 5
let status_move_pp = 15

let out_of_tries policy misses =
  match policy.status_tries with Some n -> misses >= n | None -> false

(* Each configured status user in the order tried, with its uses and
   consecutive misses so far. *)
let status_setters policy state =
  List.filter_map
    (fun (setter, uses, misses) ->
      Option.map (fun (ss : role_config) -> (ss, uses, misses)) setter)
    [
      (policy.status_setter, state.status_uses_done, state.status_misses);
      ( policy.fallback_status_setter,
        state.fallback_status_uses_done,
        state.fallback_status_misses );
    ]

let live_status_setter policy state =
  List.find_map
    (fun ((ss : role_config), uses, misses) ->
      if
        role_lost state ss.slot ss.move_slot
        || uses >= status_move_pp || out_of_tries policy misses
      then None
      else Some ss)
    (status_setters policy state)

(* A pause when the status moves were given up for leaving the foe without a
   status: retrying cannot help, and the player picks another plan. *)
let status_no_effect policy state =
  let given_up (_, _, misses) = out_of_tries policy misses in
  if List.exists given_up (status_setters policy state) then
    let tries = Option.value ~default:0 policy.status_tries in
    let reason =
      Printf.sprintf
        "status move has no effect on the foe after %d tries in a row" tries
    in
    Some (Pause_for_user reason)
  else None

let use_status state (ss : role_config) =
  use_or_switch ~active_slot:state.active_slot ~target_slot:ss.slot
    ~move_slot:ss.move_slot

let bag_heal policy = if policy.heal_item then Some Heal_active else None

(* The wall's heal move while it has PP, counted or read; else a Bag heal. *)
let wall_heal policy state (w : wall_config) =
  match w.heal_move_slot with
  | Some m
    when state.wall_move_heals_done < wall_heal_move_pp
         && not (move_out state w.slot m) ->
      Some (Use_move m)
  | Some _ | None -> bag_heal policy

let survival_for_wall policy state =
  match policy.wall with
  | Some w when state.active_slot = w.slot -> wall_heal policy state w
  | Some w when not (is_fainted state w.slot) -> Some (Switch_to w.slot)
  | Some _ | None -> bag_heal policy

(* At half HP or below, the active member takes a whole heal from the Bag:
   Full Restore, then Max Potion, as the high-risk heals of the fork's
   PokemonFRLG_AutoStoryBattlePolicy.cpp at half HP or less (its third item,
   a Hyper Potion, is left out). *)
let medicine_hp_ratio = 0.5

let next_medicine policy state =
  List.find_opt
    (fun name ->
      Option.value ~default:0 (List.assoc_opt name state.medicines_left) > 0)
    policy.medicines

let medicine_command policy state =
  match (state.active_hp_ratio, next_medicine policy state) with
  | Some ratio, Some name when ratio <= medicine_hp_ratio ->
      Some (Use_medicine name)
  | _ -> None

(* While medicine is left the wall waits for it, not its heal move. *)
let wall_waits_for_medicine policy state =
  match policy.wall with
  | Some w -> w.slot = state.active_slot && next_medicine policy state <> None
  | None -> false

let floor_command policy state =
  match state.active_hp_ratio with
  | None -> None
  | Some ratio ->
      let floor = active_hp_floor policy state.active_slot in
      if ratio >= floor || wall_waits_for_medicine policy state then None
      else survival_for_wall policy state

let survival_command policy state =
  let status_due =
    policy.reapply_status && live_status_setter policy state <> None
  in
  if Heal_reserve.holds_heals policy state ~status_due then None
  else
    match medicine_command policy state with
    | Some heal -> Some heal
    | None -> floor_command policy state

let status_or_pause policy state =
  match live_status_setter policy state with
  | Some ss -> Some (use_status state ss)
  | None -> (
      match status_no_effect policy state with
      | Some pause -> Some pause
      | None -> Some (Pause_for_user "need status before false swipe"))

(* Setup only pays while the foe's HP is high: with it low, setup is not
   allowed, and neither is switching in for it. *)
let setup_for policy state (su : setup_config) =
  if
    state.balls_thrown > 0
    || (Foe_condition.of_state policy state).hp = Low
    || state.setup_uses_done >= su.uses
    || role_lost state su.slot su.move_slot
  then None
  else if su.require_status && needs_status state then
    status_or_pause policy state
  else
    Some
      (use_or_switch ~active_slot:state.active_slot ~target_slot:su.slot
         ~move_slot:su.move_slot)

let setup_command policy state =
  Option.bind policy.setup (setup_for policy state)

let heavy_chip_for policy state ratio (hc : heavy_chipper_config) =
  if
    state.balls_thrown > 0 || ratio <= hc.foe_hp_floor
    || role_lost state hc.slot hc.move_slot
  then None
  else if hc.require_status && needs_status state then
    status_or_pause policy state
  else
    Some
      (use_or_switch ~active_slot:state.active_slot ~target_slot:hc.slot
         ~move_slot:hc.move_slot)

let heavy_chip_command policy state =
  match (state.foe_hp_ratio, policy.heavy_chipper) with
  | Some ratio, Some hc -> heavy_chip_for policy state ratio hc
  | _ -> None

(* The foe's HP bar turns red at a fifth of its HP. *)
let foe_red_zone = 0.20

let foe_statused state =
  match state.foe_status with
  | Some status -> is_statused status
  | None -> false

(* With the False Swiper gone (fainted, or False Swipe out of PP), a statused
   foe in the red is worth balls (it catches nearly as well as at 1 HP); any
   other foe above the target pauses, as balls there are only used up. *)
let swiper_lost_command policy state =
  match (policy.false_swiper, state.foe_hp_ratio) with
  | Some fs, Some ratio
    when role_lost state fs.slot fs.move_slot
         && ratio > Foe_condition.hp_threshold policy state
         && not (foe_statused state && ratio <= foe_red_zone) ->
      let why =
        if is_fainted state fs.slot then "false swiper fainted"
        else "False Swipe out of PP"
      in
      Some (Pause_for_user ("foe above HP target and " ^ why))
  | _ -> None

let chip_for_swiper policy state (fs : false_swipe_config) =
  if role_lost state fs.slot fs.move_slot then None
  else if fs.require_status && needs_status state then
    status_or_pause policy state
  else
    Some
      (use_or_switch ~active_slot:state.active_slot ~target_slot:fs.slot
         ~move_slot:fs.move_slot)

let chip_command policy state =
  match state.foe_hp_ratio with
  | None -> None
  | Some ratio ->
      if ratio <= Foe_condition.hp_threshold policy state then None
      else Option.bind policy.false_swiper (chip_for_swiper policy state)

(* At low foe HP a status move that just missed gives way to balls: its user
   may be frozen. *)
let status_gives_way policy state =
  (Foe_condition.of_state policy state).hp = Low
  && (state.status_misses > 0 || state.fallback_status_misses > 0)

let status_command policy state =
  if
    policy.reapply_status && needs_status state
    && not (status_gives_way policy state)
  then
    match live_status_setter policy state with
    | Some ss -> Some (use_status state ss)
    | None -> status_no_effect policy state
  else None

let chosen_ball policy state =
  match policy.fallback_ball with
  | Some (switch_turn, name) when state.turn >= switch_turn -> name
  | _ -> policy.ball_name

let ball_command policy state =
  match (policy.false_swiper, policy.wall) with
  | Some fs, Some w
    when fs.require_status && fs.slot <> w.slot
         && state.active_slot = fs.slot
         && not (is_fainted state w.slot) ->
      Switch_to w.slot
  | _ -> Throw_ball (chosen_ball policy state)

let limit_command policy state =
  if state.turn >= policy.max_turns then
    Some
      (Pause_for_user
         (Printf.sprintf "turn limit reached (%d)" policy.max_turns))
  else if state.balls_thrown >= policy.max_balls then
    Some
      (Pause_for_user
         (Printf.sprintf "ball limit reached (%d)" policy.max_balls))
  else None

let other_status_ball_command policy state =
  match (policy.first_ball_on_other_status, state.foe_status) with
  | Some ball, Some Other_status when state.balls_thrown = 0 ->
      Some (Throw_ball ball)
  | _ -> None

(* Safety first; a member below its floor with no heal goes on below. *)
let steps =
  [
    limit_command;
    other_status_ball_command;
    survival_command;
    setup_command;
    heavy_chip_command;
    swiper_lost_command;
    chip_command;
    status_command;
  ]

(* The first step whose command the foe's HP and status allow; a ball when
   none has one. *)
let decide policy state =
  let condition = Foe_condition.of_state policy state in
  let allowed step =
    match step policy state with
    | Some cmd when Foe_condition.allows policy state condition cmd -> Some cmd
    | Some _ | None -> None
  in
  match List.find_map allowed steps with
  | Some (Pause_for_user _)
    when condition.hp = Low && limit_command policy state = None ->
      (* At low HP the foe is worth balls, never a stop. *)
      ball_command policy state
  | Some cmd -> cmd
  | None -> ball_command policy state

let next_send_in policy ~fainted =
  List.find_opt (fun slot -> not (List.mem slot fainted)) policy.send_in_order
