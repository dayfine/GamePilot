module T = Sv_rules
module F = Json_field

let ( let* ) = F.( let* )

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

(* [wild_move]: a move slot, 0 to 3; none, the cursor's move. [wild]:
   "flee", with no [wild_move] beside it. *)
let wild_move ~where args =
  match List.assoc_opt "wild_move" args with
  | None -> Ok None
  | Some (`Int n) when n >= 0 && n < T.Action.move_slot_count -> Ok (Some n)
  | Some _ -> F.error "%swild_move must be a move slot, 0 to 3." where

let wild ~where args =
  let* move = wild_move ~where args in
  match (List.assoc_opt "wild" args, move) with
  | None, _ -> Ok (T.Walk_args.Fight move)
  | Some (`String "flee"), None -> Ok T.Walk_args.Flee
  | Some (`String "flee_and_go"), None -> Ok T.Walk_args.Flee_and_go
  | Some (`String "abort"), None -> Ok T.Walk_args.Abort
  | Some (`String ("flee" | "flee_and_go" | "abort")), Some _ ->
      F.error "%swild takes no wild_move beside it." where
  | Some _, _ ->
      F.error "%swild must be \"flee\", \"flee_and_go\" or \"abort\"." where
