type trigger = Poisoned | Hp_yellow | Hp_below
type item_kind = Hp_restore | Poison_cure
type item = Row of int | Kind of item_kind

type t = {
  item : item;
  trigger : trigger;
  max_uses : int;
  stock : int option;
  hp_below : int option;
}

let trigger_name = function
  | Poisoned -> "poisoned"
  | Hp_yellow -> "hp_yellow"
  | Hp_below -> "hp_below"

let trigger_of_name name =
  List.find_opt
    (fun t -> trigger_name t = name)
    [ Poisoned; Hp_yellow; Hp_below ]

let item_kind_name = function
  | Hp_restore -> "hp"
  | Poison_cure -> "poison_cure"

let item_kind_of_name name =
  List.find_opt (fun k -> item_kind_name k = name) [ Hp_restore; Poison_cure ]

let item_to_string = function
  | Row r -> Printf.sprintf "row %d" r
  | Kind k -> item_kind_name k

let of_max_uses n =
  if n > 0 then
    [
      {
        item = Row 0;
        trigger = Hp_yellow;
        max_uses = n;
        stock = None;
        hp_below = None;
      };
    ]
  else []

let to_string r =
  Printf.sprintf "%s when %s%s x%d%s" (item_to_string r.item)
    (trigger_name r.trigger)
    (match r.hp_below with
    | None -> ""
    | Some p -> Printf.sprintf " (HP under %d%%)" p)
    r.max_uses
    (match r.stock with None -> "" | Some n -> Printf.sprintf " (stock %d)" n)
