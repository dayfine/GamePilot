open Catch_state

let usable state (m : chip_move) =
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

(* True HP is within [hp_error] of the read ratio: safe below its least,
   sure to reach the target from its most. *)
let pick policy state plan ratio =
  let least_hp = ratio -. plan.hp_error and most_hp = ratio +. plan.hp_error in
  let target = Foe_condition.hp_threshold policy state in
  let safe =
    List.filter
      (fun (m : chip_move) -> usable state m && m.most < least_hp)
      plan.moves
  in
  match
    List.filter (fun (m : chip_move) -> most_hp -. m.least <= target) safe
  with
  | [] -> best ( > ) (fun (m : chip_move) -> m.least) safe
  | reaching -> best ( < ) (fun (m : chip_move) -> m.most) reaching
