module P = Catch_policies
module J = Json_field

let ( let* ) = Result.bind
let max_move_slot = 4
let max_party_slot = 6

let int_in ~where ~high name args =
  match J.find name args with
  | None -> Ok None
  | Some _ ->
      let* n = J.int ~where name args in
      if n >= 1 && n <= high then Ok (Some n)
      else J.error "%s%s is %d, not 1..%d" where name n high

let status_move ~where ~default args =
  let* m = int_in ~where ~high:max_move_slot "status_move" args in
  Ok (Option.value ~default m)

(* The wall comes in first after a faint: it takes the hits. *)
let wall_first wall order =
  match wall with Some w -> w :: List.filter (( <> ) w) order | None -> order

let phase1 ~where args =
  let s = P.default_phase1_slots in
  let* spore_move = status_move ~where ~default:s.spore_move args in
  let* wall_slot = int_in ~where ~high:max_party_slot "wall_slot" args in
  Ok
    {
      s with
      spore_move;
      wall_slot;
      send_in_order = wall_first wall_slot s.send_in_order;
    }

let phase2 ~where args =
  let s = P.default_phase2_slots in
  let* spore_move = status_move ~where ~default:s.spore_move args in
  Ok { s with spore_move }

let max_stat = 999

let stat_opt ~where name obj =
  match J.find name obj with
  | None -> Ok None
  | Some _ ->
      let* n = J.int ~where name obj in
      if n >= 1 && n <= max_stat then Ok (Some n)
      else J.error "%s%s is %d, not 1..%d" where name n max_stat

let chance ~where ~default name obj =
  match J.find name obj with
  | None -> Ok default
  | Some (`Float f) when f >= 0.0 && f <= 1.0 -> Ok f
  | Some (`Int ((0 | 1) as n)) -> Ok (float_of_int n)
  | Some _ -> J.error "%s%s is not a number from 0 to 1" where name

let read_chipper ~where ~slot obj : (Catch_chip_plan.chipper, string) result =
  let where = where ^ "chipper." in
  let* species = J.string ~where "species" obj in
  let* level = J.int ~where "level" obj in
  let* raw_moves = J.field ~where "moves" obj in
  let* moves = J.strings (where ^ "moves") raw_moves in
  let* attack = stat_opt ~where "attack" obj in
  let* sp_attack = stat_opt ~where "sp_attack" obj in
  let* ko_risk =
    chance ~where ~default:Catch_chip_plan.default_ko_risk "ko_risk" obj
  in
  let* ko_budget =
    chance ~where ~default:Catch_chip_plan.default_ko_budget "ko_budget" obj
  in
  if List.length moves > max_move_slot then
    J.error "%smoves lists more than %d" where max_move_slot
  else
    Ok
      ({ slot; species; level; moves; attack; sp_attack; ko_risk; ko_budget }
        : Catch_chip_plan.chipper)

let chipper ~where args =
  let* obj = J.object_opt ~where "chipper" args in
  let* wall_slot = int_in ~where ~high:max_party_slot "wall_slot" args in
  match (obj, wall_slot) with
  | None, _ -> Ok None
  | Some _, None ->
      J.error "%schipper needs wall_slot (the chipper's slot)" where
  | Some obj, Some slot ->
      Result.map Option.some (read_chipper ~where ~slot obj)
