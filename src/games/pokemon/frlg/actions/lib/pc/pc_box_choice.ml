type t = {
  named : int list;  (** The box in use first; none: every box in turn. *)
  turns : int;  (** Boxes to turn: RIGHT, or LEFT when negative. *)
  passed : int;  (** Full boxes passed when none is named. *)
}

type turn = Turn_left | Turn_right

let box_count = 14

let start named =
  let turns = match named with [] -> 0 | first :: _ -> first - 1 in
  { named; turns; passed = 0 }

let turn t =
  if t.turns > 0 then Some ({ t with turns = t.turns - 1 }, Turn_right)
  else if t.turns < 0 then Some ({ t with turns = t.turns + 1 }, Turn_left)
  else None

let full t =
  match t.named with
  | [ box ] -> Error (Printf.sprintf "Box %d is full" box)
  | box :: (next :: _ as named) -> Ok { t with named; turns = next - box }
  | [] when t.passed + 1 >= box_count -> Error "every box is full"
  | [] -> Ok { t with turns = 1; passed = t.passed + 1 }
