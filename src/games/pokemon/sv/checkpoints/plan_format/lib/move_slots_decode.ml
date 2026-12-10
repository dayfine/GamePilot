module T = Sv_rules
module F = Json_field

let move_slot_count = 4

let move_slots ~where args =
  match List.assoc_opt "moves" args with
  | None -> Ok T.Action.default_move_slots
  | Some (`List (_ :: _ as items)) ->
      let slot = function
        | `Int s when s >= 0 && s < move_slot_count -> Some s
        | _ -> None
      in
      let slots = List.filter_map slot items in
      if
        List.length slots = List.length items
        && List.length (List.sort_uniq compare slots) = List.length slots
      then Ok slots
      else
        F.error "%smoves must be distinct move slots from 0 to %d." where
          (move_slot_count - 1)
  | Some _ -> F.error "%smoves must be a non-empty list of move slots." where
