open Pokemon_rules
module F = Json_field

let ( let* ) = F.( let* )
let ( let+ ) = F.( let+ )
let slot_fields = [ "slot"; "species" ]

let slot ~where obj : (Postconditions.slot, string) result =
  let* () =
    match List.find_opt (fun (k, _) -> not (List.mem k slot_fields)) obj with
    | Some (key, _) -> F.error "%s%s is not a known field." where key
    | None -> Ok ()
  in
  let* slot = F.int ~where "slot" obj in
  if slot < 1 || slot > 6 then
    F.error "%sslot %d is not a party slot (1-6)." where slot
  else
    let+ species = F.string ~where "species" obj in
    { Postconditions.slot; species }

(* [party_slots] goes with [party_includes] (or alone): [party] names every
   slot already. The fields are read in the order the decoder that raised read
   them: slots, then party_includes, then party. *)
let party ~where obj : (Postconditions.party option, string) result =
  let species key = F.map_option (F.strings (where ^ key)) (F.find key obj) in
  let* slots = F.records ~where "party_slots" obj slot in
  let* includes = species "party_includes" in
  let* in_order = species "party" in
  match (in_order, includes, slots) with
  | Some _, Some _, _ ->
      F.error "%sparty and party_includes: one or the other, not both." where
  | Some _, None, _ :: _ ->
      F.error "%sparty_slots goes with party_includes, not party." where
  | Some list, None, [] -> Ok (Some (Postconditions.Party_in_order list))
  | None, Some members, slots -> Ok (Some (Party_includes { members; slots }))
  | None, None, [] -> Ok None
  | None, None, slots -> Ok (Some (Party_includes { members = []; slots }))
