type carry = {
  hp : int;
  max_hp : int;
  status : Turn_policy.status;
  bag : (string * int) list;
}

let super_potion_hp = 50
let two_super_potions_hp = 100

let spare ~bag ~reserve item =
  Int.max 0
    (Fight_budget.bag_count bag item - Fight_budget.bag_count reserve item)

let status_cure_for ~bag ~reserve status =
  let cures =
    match (status, Policy_types.cure_of status) with
    | Turn_policy.Healthy, _ -> []
    | _, Some own -> [ own; "full-heal" ]
    | _, None -> [ "full-heal" ]
  in
  List.find_opt (fun item -> spare ~bag ~reserve item > 0) cures

let plan_hp_positive ~bag ~reserve missing =
  let sp = spare ~bag ~reserve "super-potion" in
  let fr = spare ~bag ~reserve "full-restore" in
  if missing <= super_potion_hp && sp >= 1 then [ "super-potion" ]
  else if missing <= two_super_potions_hp && sp >= 2 then
    [ "super-potion"; "super-potion" ]
  else if fr >= 1 then [ "full-restore" ]
  else
    let needed = (missing + super_potion_hp - 1) / super_potion_hp in
    List.init (Int.min sp needed) (fun _ -> "super-potion")

let plan_hp ~bag ~reserve missing =
  if missing <= 0 then [] else plan_hp_positive ~bag ~reserve missing

let plan ?(need_elixir = false) ~reserve (c : carry) =
  let missing = Int.max 0 (c.max_hp - c.hp) in
  let hp_items = plan_hp ~bag:c.bag ~reserve missing in
  let cures_status = List.mem "full-restore" hp_items in
  let status_items =
    if cures_status then []
    else Option.to_list (status_cure_for ~bag:c.bag ~reserve c.status)
  in
  let pp_items =
    if not need_elixir then []
    else if spare ~bag:c.bag ~reserve "elixir" > 0 then [ "elixir" ]
    else if spare ~bag:c.bag ~reserve "max-elixir" > 0 then [ "max-elixir" ]
    else []
  in
  status_items @ hp_items @ pp_items

let check_contract ~bag ~contract =
  let shortages =
    List.filter_map
      (fun (slug, need) ->
        let have = Fight_budget.bag_count bag slug in
        if have < need then Some (Printf.sprintf "%s %d/%d" slug have need)
        else None)
      contract
  in
  match shortages with [] -> Ok () | missing -> Error missing
