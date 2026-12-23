module P = Pokemon_engine.Plan
module R = Frlg_actions.Action_requests

type t =
  | Leaves of string list
  | Takes of string
  | Swaps of int * int
  | Swaps_to of string * int

(* Actions that move a member between the party and a Day Care: no box sees
   it. *)
let daycare_actions =
  [ Frlg_actions.Daycare_leave.name; Frlg_actions.Daycare_take.name ]

let party_swap = "party_swap"

(* A party_swap the census can follow: two slots, or a species to a slot. *)
let known_swap ~options args =
  match R.decode ~options Frlg_actions.Mart_plan.empty party_swap args with
  | Ok (Party_swap (Slots (a, b))) -> Some (`Slots (a, b))
  | Ok (Party_swap (By_species (s, slot))) -> Some (`Species (s, slot))
  | _ -> None

(* Whether the event makes a party move {!of_event} lists. *)
let rec moves_party ~options (e : P.event) =
  match (e.kind, e.way) with
  | Branch { then_; else_; _ }, _ ->
      List.exists (moves_party ~options) (then_ @ else_)
  | Named_action args, Some action when action = party_swap ->
      known_swap ~options args <> None
  | Named_action _, Some action -> List.mem action daycare_actions
  | _ -> false

let move_of_args ~options args = function
  | Some action when action = party_swap -> (
      match known_swap ~options args with
      | Some (`Slots (a, b)) -> Ok [ Swaps (a, b) ]
      | Some (`Species (s, slot)) -> Ok [ Swaps_to (s, slot) ]
      | None -> Error "a party_swap the census cannot follow")
  | Some action when action = Frlg_actions.Daycare_leave.name ->
      Result.map
        (fun s -> [ Leaves s ])
        (Frlg_actions.Daycare_leave.decode args)
  | Some action when action = Frlg_actions.Daycare_take.name ->
      Result.map
        (fun (a : Frlg_actions.Daycare_take.args) -> [ Takes a.species ])
        (Frlg_actions.Daycare_take.decode args)
  | _ -> Ok []

let of_event ~options (e : P.event) =
  match e.kind with
  | _ when not (moves_party ~options e) -> Ok []
  | Branch _ -> Error (e.id ^ ": a party move in a branch")
  | _ when e.skip_if <> [] ->
      Error (e.id ^ ": a party move that may be skipped (skip_if)")
  | Named_action args ->
      Result.map_error
        (fun m -> e.id ^ ": " ^ m)
        (move_of_args ~options args e.way)
  | _ -> Ok []

let swaps_slots = function
  | Swaps _ | Swaps_to _ -> true
  | Leaves _ | Takes _ -> false
