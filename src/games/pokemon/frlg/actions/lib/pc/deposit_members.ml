module R = Action_requests

let needs_read identities =
  List.exists
    (fun (i : R.identity) -> i.knows <> [] || i.species = None)
    identities

let read_moves identities species =
  List.exists
    (fun (i : R.identity) -> i.knows <> [] && i.species = Some species)
    identities

let no_member (i : R.identity) =
  Pokemon_engine.Failure.cause ~repeats:true "no_member"
    ("no " ^ R.identity_text i ^ " in the party as read")

let knows_all knows (m : Room_policy.member) =
  match m.moves with
  | Some moves -> List.for_all (fun k -> List.mem k moves) knows
  | None -> false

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

(* The last member of the species still in [left]: its slot, and [left]
   without it. *)
let take_last species left =
  List.find_opt (fun (_, s) -> s = species) (List.rev left)
  |> Option.map (fun (slot, _) -> (slot, List.remove_assoc slot left))

let emptied_slots party targets =
  let named = stored_slots targets in
  let left =
    List.filteri
      (fun i _ -> not (List.mem (i + 1) named))
      (List.mapi (fun i s -> (i + 1, s)) (Party_roster.to_list party))
  in
  let take acc (t : Pc_deposit_steps.target) =
    match (acc, t.slot) with
    | None, _ | Some _, Some _ -> acc
    | Some (left, slots), None ->
        Option.map
          (fun (slot, left) -> (left, slot :: slots))
          (take_last t.species left)
  in
  Option.map
    (fun (_, slots) -> List.sort compare slots)
    (List.fold_left take (Some (left, named)) targets)
