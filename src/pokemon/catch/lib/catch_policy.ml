open Catch_state

(* A role's Pokémon that cannot use its move: fainted, the move out, or the
   move blocked while it stays in. *)
let role_lost state slot move_slot =
  is_fainted state slot
  || move_out state slot move_slot
  || move_blocked state slot move_slot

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

let wall_heal_move_pp = 5
let bag_heal policy = if policy.heal_item then Some Heal_active else None

(* The wall's heal move while it has PP, counted or read; else a Bag heal. *)
let wall_heal policy state (w : wall_config) =
  match w.heal_move_slot with
  | Some m
    when state.wall_move_heals_done < wall_heal_move_pp
         && (not (move_out state w.slot m))
         && not (move_blocked state w.slot m) ->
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
let next_medicine policy state = List.find_opt (holds state) policy.medicines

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
    policy.reapply_status && Status_users.live policy state <> None
  in
  if Heal_reserve.holds_heals policy state ~status_due then None
  else
    match medicine_command policy state with
    | Some heal -> Some heal
    | None -> floor_command policy state

(* A role that wants the foe statused first gets the status while a status
   user is left; with none left the catch goes on without it. *)
let status_first policy state ~require_status =
  if require_status && Status_users.needs_status state then
    Option.map (Status_users.use policy state) (Status_users.live policy state)
  else None

(* A chipping role's turn: the status it waits for, else its move. *)
let chip_turn policy state ~require_status ~slot ~move_slot =
  match status_first policy state ~require_status with
  | Some status -> status
  | None ->
      use_or_switch ~active_slot:state.active_slot ~target_slot:slot ~move_slot

(* Poison or burn takes the foe's HP down each turn: no chipping or setup,
   and no switch in for them; balls instead ({!Foe_condition}). *)
let hurt_each_turn policy state =
  (Foe_condition.of_state policy state).status = Hurt_each_turn

(* Setup only pays while the foe's HP is high: with it low, setup is not
   allowed, and neither is switching in for it. *)
let setup_for policy state (su : setup_config) =
  if
    state.balls_thrown > 0
    || (Foe_condition.of_state policy state).hp = Low
    || hurt_each_turn policy state
    || state.setup_uses_done >= su.uses
    || role_lost state su.slot su.move_slot
  then None
  else if su.require_status && Status_users.needs_status state then
    status_first policy state ~require_status:true
  else
    Some
      (use_or_switch ~active_slot:state.active_slot ~target_slot:su.slot
         ~move_slot:su.move_slot)

let setup_command policy state =
  Option.bind policy.setup (setup_for policy state)

let heavy_chip_for policy state ratio (hc : heavy_chipper_config) =
  if
    state.balls_thrown > 0 || ratio <= hc.foe_hp_floor
    || hurt_each_turn policy state
    || role_lost state hc.slot hc.move_slot
  then None
  else
    Some
      (chip_turn policy state ~require_status:hc.require_status ~slot:hc.slot
         ~move_slot:hc.move_slot)

let heavy_chip_command policy state =
  match (state.foe_hp_ratio, policy.heavy_chipper) with
  | Some ratio, Some hc -> heavy_chip_for policy state ratio hc
  | _ -> None

let chip_for_swiper policy state (fs : false_swipe_config) =
  if role_lost state fs.slot fs.move_slot || hurt_each_turn policy state then
    None
  else
    Some
      (chip_turn policy state ~require_status:fs.require_status ~slot:fs.slot
         ~move_slot:fs.move_slot)

let plan_turn policy state (plan : Chip_plan.t) (m : Chip_plan.move) =
  chip_turn policy state ~require_status:plan.require_status ~slot:m.slot
    ~move_slot:m.move_slot

let plan_chip policy state ratio plan =
  Option.map
    (plan_turn policy state plan)
    (Chip_choice.pick policy state plan ratio)

(* A safe chip move worked out from damage, else False Swipe. *)
let planned_chip policy state ratio =
  match
    if hurt_each_turn policy state then None
    else Option.bind policy.chip_plan (plan_chip policy state ratio)
  with
  | Some cmd -> Some cmd
  | None -> Option.bind policy.false_swiper (chip_for_swiper policy state)

let chip_command policy state =
  match state.foe_hp_ratio with
  | None -> None
  | Some ratio ->
      if ratio <= Foe_condition.hp_threshold policy state then None
      else planned_chip policy state ratio

(* At low foe HP a status move that just missed gives way to balls: its user
   may be frozen. A blocked one (Taunt) did not miss: its user goes out and
   back in ({!Status_users.use}). *)
let status_gives_way policy state =
  (Foe_condition.of_state policy state).hp = Low
  && (state.status_misses > 0 || state.fallback_status_misses > 0)

let status_command policy state =
  if
    policy.reapply_status
    && Status_users.needs_status state
    && not (status_gives_way policy state)
  then
    Option.map (Status_users.use policy state) (Status_users.live policy state)
  else None

let chosen_ball policy state =
  match policy.fallback_ball with
  | Some (switch_turn, name) when state.turn >= switch_turn -> name
  | _ -> policy.ball_name

(* The wall takes the hits while balls fly: after a status False Swiper, or
   whoever is out when the catch chips by plan. *)
let wall_for_balls policy state (w : wall_config) =
  state.active_slot <> w.slot
  && (not (is_fainted state w.slot))
  &&
  match (policy.chip_plan, policy.false_swiper) with
  | Some _, _ -> true
  | None, Some fs -> fs.require_status && state.active_slot = fs.slot
  | None, None -> false

let ball_command policy state =
  match policy.wall with
  | Some w when wall_for_balls policy state w -> Switch_to w.slot
  | Some _ | None -> Throw_ball (chosen_ball policy state)

(* A fainted member the catch wants back: the chipper whose move would be the
   chip were it standing, else the wall meant for the balls. *)
let standing state slot =
  { state with fainted = List.filter (( <> ) slot) state.fainted }

let would_chip policy state plan ratio slot =
  match Chip_choice.pick policy (standing state slot) plan ratio with
  | Some (m : Chip_plan.move) -> m.slot = slot
  | None -> false

let chip_wanted policy state ratio =
  ratio > Foe_condition.hp_threshold policy state
  && (not (hurt_each_turn policy state))
  && planned_chip policy state ratio = None

let chipper_to_revive policy state =
  match (policy.chip_plan, state.foe_hp_ratio) with
  | Some plan, Some ratio when chip_wanted policy state ratio ->
      List.find_opt
        (would_chip policy state plan ratio)
        (List.sort_uniq compare state.fainted)
  | _ -> None

let wall_to_revive policy state =
  match policy.wall with
  | Some w
    when is_fainted state w.slot
         && wall_for_balls policy (standing state w.slot) w ->
      Some w.slot
  | Some _ | None -> None

let revive_target policy state =
  List.find_map (fun f -> f policy state) [ chipper_to_revive; wall_to_revive ]

let revive_command policy state =
  match List.find_opt (holds state) policy.revives with
  | None -> None
  | Some item ->
      Option.map
        (fun slot -> Revive { item; slot })
        (revive_target policy state)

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

(* Safety first; a member below its floor with no heal goes on below. A cure
   for our member's status comes next, even with the foe asleep: a paralysed
   member moves after the foe, and loses the turn its status move is due. *)
let steps =
  [
    limit_command;
    survival_command;
    Status_cure.command;
    revive_command;
    setup_command;
    heavy_chip_command;
    chip_command;
    status_command;
  ]

(* The first step whose command the foe's HP and status allow; a ball when
   none has one. Losing a target is the worst outcome, so a ball stands in
   where no step can help. Only a limit stops the catch: a plan it cannot follow
   (no status user left, no False Swiper) throws balls. *)
let decide policy state =
  let condition = Foe_condition.of_state policy state in
  let allowed step =
    match step policy state with
    | Some cmd when Foe_condition.allows policy state condition cmd -> Some cmd
    | Some _ | None -> None
  in
  match List.find_map allowed steps with
  | Some cmd -> cmd
  | None -> ball_command policy state

let next_send_in policy ~fainted =
  List.find_opt (fun slot -> not (List.mem slot fainted)) policy.send_in_order
