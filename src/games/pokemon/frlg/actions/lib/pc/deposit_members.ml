module R = Action_requests

let needs_read identities =
  List.exists
    (fun (i : R.identity) -> i.knows <> [] || i.species = None)
    identities

let read_moves identities species =
  List.exists
    (fun (i : R.identity) ->
      i.knows <> [] && (i.species = None || i.species = Some species))
    identities

let no_member (i : R.identity) =
  Pokemon_engine.Failure.cause ~repeats:true "no_member"
    ("no " ^ R.identity_text i ^ " in the party as read")

(* No [knows] fits any member, its moves read or not: a read for a slot alone
   skips the moves page. *)
let knows_all knows (m : Room_policy.member) =
  match m.moves with
  | Some moves -> List.for_all (fun k -> List.mem k moves) knows
  | None -> knows = []

(* The member an identity names in the party as read. *)
let find members (i : R.identity) =
  let fits (m : Room_policy.member) =
    Option.fold ~none:true ~some:(fun s -> s = m.species) i.species
    && Option.fold ~none:true ~some:(fun s -> s = m.slot) i.slot
    && knows_all i.knows m
  in
  let found = List.rev (List.filter fits members) in
  Option.to_result ~none:(no_member i) (List.nth_opt found 0)

let target_of_read members i =
  Result.map
    (fun (m : Room_policy.member) ->
      Pc_deposit_steps.in_slot ~slot:m.slot m.species)
    (find members i)

(* Without a read: a slot and its species, checked on the PC. *)
let target_as_named (i : R.identity) =
  match (i.slot, i.species) with
  | Some slot, Some species -> Ok (Pc_deposit_steps.in_slot ~slot species)
  | _ -> Error (no_member i)

let resolve members identities =
  let target =
    match members with
    | Some members -> target_of_read members
    | None -> target_as_named
  in
  let rec go acc = function
    | [] -> Ok (List.rev acc)
    | i :: rest -> Result.bind (target i) (fun t -> go (t :: acc) rest)
  in
  go [] identities

let stored_slots targets =
  List.filter_map (fun (t : Pc_deposit_steps.target) -> t.slot) targets

let present members species =
  List.filter_map
    (fun (m : Room_policy.member) ->
      if List.mem m.species species then
        Some (Pc_deposit_steps.in_slot ~slot:m.slot m.species)
      else None)
    members

let after_deposit party (targets : Pc_deposit_steps.target list) =
  let slots = stored_slots targets in
  let kept =
    List.filteri
      (fun i _ -> not (List.mem (i + 1) slots))
      (Party_roster.to_list party)
  in
  List.fold_left
    (fun p (t : Pc_deposit_steps.target) ->
      if t.slot = None then Party_roster.remove p t.species else p)
    (Party_roster.of_list kept)
    targets
