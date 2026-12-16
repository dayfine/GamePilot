module Failure = Pokemon_engine.Failure

(* [stand_ins]: (the plan's species, the species caught in its place). *)
type t = { members : string list; stand_ins : (string * string) list }

let of_list species =
  if List.length species > Action_args.party_slots then
    invalid_arg "Party_roster.of_list: more than six members"
  else { members = species; stand_ins = [] }

let of_read species = of_list (List.map (Option.value ~default:"?") species)

let of_string text =
  String.split_on_char ',' text
  |> List.map String.trim
  |> List.filter (fun s -> s <> "")
  |> of_list

let to_list t = t.members
let size t = List.length t.members

let slot_of t species =
  List.find_map Fun.id
    (List.mapi
       (fun i s -> if s = species then Some (i + 1) else None)
       t.members)

let resolve t (member : Action_args.member) =
  match member with
  | Slot n -> Ok n
  | Species s ->
      let missing =
        s ^ " is not in the party (" ^ String.concat ", " t.members ^ ")"
      in
      Option.to_result
        ~none:(Failure.cause ~repeats:true "not_in_party" missing)
        (slot_of t s)

let swap t a b =
  let at i = List.nth_opt t.members (i - 1) in
  let members =
    List.mapi
      (fun i s ->
        if i + 1 = a then Option.value (at b) ~default:s
        else if i + 1 = b then Option.value (at a) ~default:s
        else s)
      t.members
  in
  { t with members }

let replace t ~slot species =
  {
    t with
    members =
      List.mapi (fun i s -> if i + 1 = slot then species else s) t.members;
  }

let add t species =
  if size t >= Action_args.party_slots then t
  else { t with members = t.members @ [ species ] }

let last_slot_of t species =
  List.fold_left
    (fun found (i, s) -> if s = species then Some i else found)
    None
    (List.mapi (fun i s -> (i + 1, s)) t.members)

let remove t species =
  match last_slot_of t species with
  | None -> t
  | Some slot ->
      { t with members = List.filteri (fun i _ -> i + 1 <> slot) t.members }

let stand_in t ~for_ caught =
  { t with stand_ins = (for_, caught) :: List.remove_assoc for_ t.stand_ins }

let standing_in t species =
  match (slot_of t species, List.assoc_opt species t.stand_ins) with
  | None, Some caught when slot_of t caught <> None -> Some caught
  | _ -> None
