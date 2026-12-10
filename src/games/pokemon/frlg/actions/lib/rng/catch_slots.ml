module B = Battle_catch_steps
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
  let s = B.default_phase1_slots in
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
  let s = B.default_phase2_slots in
  let* spore_move = status_move ~where ~default:s.spore_move args in
  Ok { s with spore_move }
