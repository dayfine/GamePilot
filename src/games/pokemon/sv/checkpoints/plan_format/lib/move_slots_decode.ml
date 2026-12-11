module T = Sv_rules
module F = Json_field

(* The list at [key]: distinct slots from 0 to 3, at least one; [None] when
   the plan leaves it out. *)
let slots_opt ~where key args =
  match List.assoc_opt key args with
  | None -> Ok None
  | Some (`List (_ :: _ as items)) ->
      let slot = function
        | `Int s when s >= 0 && s < T.Action.move_slot_count -> Some s
        | _ -> None
      in
      let slots = List.filter_map slot items in
      if
        List.length slots = List.length items
        && List.length (List.sort_uniq compare slots) = List.length slots
      then Ok (Some slots)
      else
        F.error "%s%s must be distinct move slots from 0 to %d." where key
          (T.Action.move_slot_count - 1)
  | Some _ -> F.error "%s%s must be a non-empty list of move slots." where key

let move_slots ~where args =
  Result.map
    (Option.value ~default:T.Action.default_move_slots)
    (slots_opt ~where "moves" args)

let partner_move_slots ~where args = slots_opt ~where "partner_moves" args

(* [move_schedule]: slots from 0 to 3, repeats allowed; absent, [[]]. *)
let move_schedule ~where args =
  let slot = function
    | `Int s when s >= 0 && s < T.Action.move_slot_count -> Some s
    | _ -> None
  in
  match List.assoc_opt "move_schedule" args with
  | None -> Ok []
  | Some (`List (_ :: _ as items)) -> (
      match List.filter_map slot items with
      | slots when List.length slots = List.length items -> Ok slots
      | _ ->
          F.error "%smove_schedule must be move slots from 0 to %d." where
            (T.Action.move_slot_count - 1))
  | Some _ ->
      F.error "%smove_schedule must be a non-empty list of move slots." where

(* [wild_move]: a move slot, 0 to 3; none, the cursor's move. *)
let wild_move ~where args =
  match List.assoc_opt "wild_move" args with
  | None -> Ok None
  | Some (`Int n) when n >= 0 && n < T.Action.move_slot_count -> Ok (Some n)
  | Some _ -> F.error "%swild_move must be a move slot, 0 to 3." where
