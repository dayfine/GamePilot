type t = {
  mutable active_slot : int;
  party_order : int array;
  last_move_by_slot : (int, int) Hashtbl.t;
}

let visual_row_of tr slot =
  let len = Array.length tr.party_order in
  let rec loop i =
    if i >= len then max 0 (slot - 1)
    else if tr.party_order.(i) = slot then i
    else loop (i + 1)
  in
  loop 0

let swap_to tr slot =
  let row = visual_row_of tr slot in
  if row > 0 && row < Array.length tr.party_order then (
    let prev = tr.party_order.(0) in
    tr.party_order.(0) <- tr.party_order.(row);
    tr.party_order.(row) <- prev);
  tr.active_slot <- slot;
  row

let lead_rows ~party_size ~lead =
  List.init party_size (fun i ->
      let slot = i + 1 in
      if i = 0 then lead else if slot = lead then 1 else slot)

let check_rows rows =
  let n = List.length rows in
  let expected = List.init n (fun i -> i + 1) in
  if n = 0 then Error "no party rows given"
  else if List.sort compare rows <> expected then
    Error
      (Printf.sprintf "party rows %s are not slots 1..%d each once"
         (String.concat "," (List.map string_of_int rows))
         n)
  else Ok rows

let of_rows rows =
  let party_order = Array.of_list rows in
  {
    active_slot = (if Array.length party_order > 0 then party_order.(0) else 1);
    party_order;
    last_move_by_slot = Hashtbl.create (Array.length party_order);
  }

let rows tr = Array.to_list tr.party_order
let active_slot tr = tr.active_slot

let last_move tr =
  Option.value ~default:1 (Hashtbl.find_opt tr.last_move_by_slot tr.active_slot)

let record_move tr move_slot =
  Hashtbl.replace tr.last_move_by_slot tr.active_slot move_slot
