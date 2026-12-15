open Engine_plan_format.Plan_fields
module F = Json_field
module Move = Sv_rules.Remember_move

let ( let* ) = F.( let* )

type limits = { party_size : int; move_slots : int }

let limits = { party_size = 6; move_slots = Sv_rules.Action.move_slot_count }

let member ~where args =
  let* member = F.int ~where "member" args in
  if member >= 1 && member <= limits.party_size then Ok member
  else
    F.error "%smember must be a party slot from 1 to %d." where
      limits.party_size

let row ~where args =
  match List.assoc_opt "row" args with
  | None | Some `Null -> Ok None
  | Some (`Int row) when row >= 0 -> Ok (Some row)
  | Some _ -> F.error "%srow must be 0 or more, or null." where

let move_type ~where args =
  let* name = F.string ~where "type" args in
  match Sv_rules.Move_type.of_name name with
  | Some t -> Ok t
  | None -> F.error "%stype: unknown move type %S." where name

let forget_slot ~where args =
  match List.assoc_opt "forget_slot" args with
  | None | Some `Null -> Ok None
  | Some (`Int slot) when slot >= 1 && slot <= limits.move_slots ->
      Ok (Some slot)
  | Some _ ->
      F.error "%sforget_slot must be a move slot from 1 to %d, or null." where
        limits.move_slots

let move ~where args : (Move.t, string) result =
  let* () = known_fields_only ~where [ "row"; "type"; "forget_slot" ] args in
  let* row = row ~where args in
  let* move_type = move_type ~where args in
  let* forget_slot = forget_slot ~where args in
  Ok { Move.row; move_type; forget_slot }

let remember_moves ~where args =
  let* () = known_fields_only ~where [ "member"; "moves" ] args in
  let* member = member ~where args in
  let* moves = F.records ~where "moves" args move in
  if moves = [] then F.error "%smoves must list at least one move." where
  else Ok (Sv_rules.Action.Menu (Remember_moves { member; moves }))

let type_named ~where name =
  match Sv_rules.Move_type.of_name name with
  | Some t -> Ok t
  | None -> F.error "%smoves: unknown move type %S." where name

let move_types ~where args =
  let* field = F.field ~where "moves" args in
  let* names = F.strings (where ^ "moves") field in
  let* moves = F.map_list (type_named ~where) names in
  if moves = [] || List.length moves > limits.move_slots then
    F.error "%smoves must list 1 to %d move types." where limits.move_slots
  else Ok moves

let party_slot ~where args : (Sv_rules.Action.party_slot, string) result =
  let* () = known_fields_only ~where [ "slot"; "moves" ] args in
  let* slot = F.int ~where "slot" args in
  let* moves = move_types ~where args in
  if slot >= 1 && slot <= limits.party_size then
    Ok { Sv_rules.Action.slot; moves }
  else
    F.error "%sslot must be a party slot from 1 to %d." where limits.party_size

let party_check ~where args =
  let* () = known_fields_only ~where [ "slots" ] args in
  let* slots = F.records ~where "slots" args party_slot in
  let numbers =
    List.map (fun (s : Sv_rules.Action.party_slot) -> s.slot) slots
  in
  if slots = [] then F.error "%sslots must list at least one slot." where
  else if List.length (List.sort_uniq compare numbers) <> List.length numbers
  then F.error "%sslots: a party slot is listed twice." where
  else Ok (Sv_rules.Action.Menu (Party_check { slots }))

let lead_with ~where args =
  let* () = known_fields_only ~where [ "moves" ] args in
  let* moves = move_types ~where args in
  Ok (Sv_rules.Action.Menu (Lead_with { moves }))

let action_of_plan = function
  | "remember_moves" -> Some remember_moves
  | "lead_with" -> Some lead_with
  | "party_check" -> Some party_check
  | _ -> None
