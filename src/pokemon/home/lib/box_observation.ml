module B = Box_view

type t = {
  home_box : int;
  moved : int list;
  marked : int list;
  refused : int list;
  empty : int list;
}

let slot_number (s : B.slot) = (s.row * B.columns) + s.col + 1

let of_deposit ~home_box (seen : Partial_box.deposit_outcome) =
  let numbers slots = List.sort compare (List.map slot_number slots) in
  let moved = numbers seen.entered in
  let marked = numbers seen.marked in
  let refused = numbers seen.refused in
  let held = moved @ marked @ refused in
  let empty =
    List.filter
      (fun n -> not (List.mem n held))
      (List.init (B.columns * B.slot_rows) succ)
  in
  { home_box; moved; marked; refused; empty }

let unread ~home_box e =
  Printf.sprintf
    "HOME box %d's slots unread before its move (%s): not observed." home_box e

let of_whole_box ~log ~home_box = function
  | Ok entered ->
      Some (of_deposit ~home_box { entered; marked = []; refused = [] })
  | Error e ->
      log (unread ~home_box e);
      None
