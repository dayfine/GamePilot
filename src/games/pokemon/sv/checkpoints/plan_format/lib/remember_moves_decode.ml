open Engine_plan_format.Plan_fields
module F = Json_field
module Move = Sv_rules.Remember_move

let ( let* ) = F.( let* )

type limits = { party_size : int; move_slots : int }

let limits = { party_size = 6; move_slots = 4 }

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
  else Ok (Sv_rules.Action.Remember_moves { member; moves })

let type_named ~where name =
  match Sv_rules.Move_type.of_name name with
  | Some t -> Ok t
  | None -> F.error "%smoves: unknown move type %S." where name

let lead_with ~where args =
  let* () = known_fields_only ~where [ "moves" ] args in
  let* field = F.field ~where "moves" args in
  let* names = F.strings (where ^ "moves") field in
  let* moves = F.map_list (type_named ~where) names in
  if moves = [] || List.length moves > limits.move_slots then
    F.error "%smoves must list 1 to %d move types." where limits.move_slots
  else Ok (Sv_rules.Action.Lead_with { moves })
