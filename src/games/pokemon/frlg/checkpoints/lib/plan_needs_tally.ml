module A = Frlg_actions

type acc = {
  members : (string * string) list;
  brought : string list;
  money : (int * string) list;
  items : (string * string) list;
  bought : (string * int) list;
  knows : (string * string) list;
  badges : (string * string) list;
  deposits : (string * string) list;
  without_mail : string option;
  capture_extras : Need.t list;
}

let empty =
  {
    members = [];
    brought = [];
    money = [];
    items = [];
    bought = [];
    knows = [];
    badges = [];
    deposits = [];
    without_mail = None;
    capture_extras = [];
  }

let field_move_users = A.Action_args.field_move_users

let use_move action acc move =
  if List.mem_assoc move acc.knows then acc
  else { acc with knows = (move, action) :: acc.knows }

let field_move action acc =
  use_move action acc (List.assoc action field_move_users)

let use_badge action acc =
  match A.Action_args.badge_needed action with
  | Some badge when not (List.mem_assoc badge acc.badges) ->
      { acc with badges = (badge, action) :: acc.badges }
  | _ -> acc

let bring species acc = { acc with brought = species @ acc.brought }

let use_member action acc species =
  if List.mem species acc.brought || List.mem_assoc species acc.members then acc
  else { acc with members = (species, action) :: acc.members }

let use_action_member action acc = function
  | A.Action_args.Species s -> use_member action acc s
  | A.Action_args.Slot _ -> acc

let deposit action acc species =
  if List.mem species acc.brought || List.mem_assoc species acc.deposits then
    acc
  else { acc with deposits = (species, action) :: acc.deposits }

let use_item action acc item =
  match List.assoc_opt item acc.bought with
  | Some n when n > 0 ->
      { acc with bought = (item, n - 1) :: List.remove_assoc item acc.bought }
  | _ -> { acc with items = (item, action) :: acc.items }

let rec use_items action acc item count =
  if count <= 0 then acc
  else use_items action (use_item action acc item) item (count - 1)

let gain acc (item, quantity) =
  let had = Option.value (List.assoc_opt item acc.bought) ~default:0 in
  {
    acc with
    bought = (item, had + quantity) :: List.remove_assoc item acc.bought;
  }
