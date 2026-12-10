open Catch_state

let usable state (m : Chip_plan.move) =
  not
    (is_fainted state m.slot
    || move_out state m.slot m.move_slot
    || move_blocked state m.slot m.move_slot)

(* The first of the moves whose [key] is best by [better]. *)
let best better key moves =
  let keep acc m = if better (key m) (key acc) then m else acc in
  match moves with
  | [] -> None
  | first :: rest -> Some (List.fold_left keep first rest)

(* Of the moves, the weakest sure to reach the target from the most HP the
   foe can have, else the strongest. *)
let prefer ~most_hp ~target moves =
  match
    List.filter (fun (m : Chip_plan.move) -> most_hp -. m.least <= target) moves
  with
  | [] -> best ( > ) (fun (m : Chip_plan.move) -> m.least) moves
  | reaching -> best ( < ) (fun (m : Chip_plan.move) -> m.most) reaching

(* True HP is within [hp_error] of the read ratio. *)
let pick policy state (plan : Chip_plan.t) ratio =
  let least_hp = ratio -. plan.hp_error and most_hp = ratio +. plan.hp_error in
  let target = Foe_condition.hp_threshold policy state in
  let moves = List.filter (usable state) plan.moves in
  let risky (m : Chip_plan.move) =
    state.ko_risk_spent < plan.ko_budget
    && Chip_plan.ko_chance m least_hp <= plan.ko_risk
  in
  match List.filter (fun (m : Chip_plan.move) -> m.most < least_hp) moves with
  | [] -> prefer ~most_hp ~target (List.filter risky moves)
  | safe -> prefer ~most_hp ~target safe

let chosen (plan : Chip_plan.t) state move_slot =
  List.find_opt
    (fun (m : Chip_plan.move) ->
      m.slot = state.active_slot && m.move_slot = move_slot)
    plan.moves

let spent policy state cmd =
  match (cmd, policy.chip_plan, state.foe_hp_ratio) with
  | Use_move move_slot, Some plan, Some ratio ->
      Option.fold ~none:0.0
        ~some:(fun m -> Chip_plan.ko_chance m (ratio -. plan.hp_error))
        (chosen plan state move_slot)
  | _ -> 0.0

let spend ~log policy state cmd so_far =
  let ko = spent policy state cmd in
  if ko <= 0.0 then so_far
  else
    let total = so_far +. ko in
    log
      (Printf.sprintf "Chip KO chance %.1f%%, %.1f%% this battle" (ko *. 100.0)
         (total *. 100.0));
    total
