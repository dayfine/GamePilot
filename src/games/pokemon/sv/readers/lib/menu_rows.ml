type t = Party | Row of int

let bag_row = 0
let rows = 6
let party : Switch.Native_box.t = { x = 250; y = 175; w = 80; h = 25 }
let row_step = 80
let first_row : Switch.Native_box.t = { x = 1700; y = 265; w = 80; h = 30 }
let max_spread = 30.

let strips =
  ("sv.menu_rows.party", Party, party)
  :: List.init rows (fun i ->
         ( Printf.sprintf "sv.menu_rows.row%d" i,
           Row i,
           Switch.Native_box.shifted ~dy:(i * row_step) first_row ))

let probes ~picture =
  List.concat_map
    (fun (id, _, box) -> Switch.Box_color.probe ~picture ~id box)
    strips

let lit m id =
  match Switch.Box_color.read m id with
  | Some s ->
      Menu_colors.yellow s && Switch.Solid_color.sum s.stddev <= max_spread
  | None -> false

let read m =
  match List.filter (fun (id, _, _) -> lit m id) strips with
  | [ (_, place, _) ] -> Some place
  | _ -> None
