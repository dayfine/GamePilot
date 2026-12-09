type trigger = Poisoned | Hp_yellow | Hp_below

type t = {
  row : int;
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

let of_max_uses n =
  if n > 0 then
    [
      {
        row = 0;
        trigger = Hp_yellow;
        max_uses = n;
        stock = None;
        hp_below = None;
      };
    ]
  else []

let to_string r =
  Printf.sprintf "row %d when %s%s x%d%s" r.row (trigger_name r.trigger)
    (match r.hp_below with
    | None -> ""
    | Some p -> Printf.sprintf " (HP under %d%%)" p)
    r.max_uses
    (match r.stock with None -> "" | Some n -> Printf.sprintf " (stock %d)" n)
