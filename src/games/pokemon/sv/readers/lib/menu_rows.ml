(* A highlight is a yellow bar, read on a strip near its end: the lead card's
   (x 250 to 330, y 175 to 200; (244, 204, 0), stddevs summing to 2) and each
   row's (x 1700 to 1780, y 265 to 295, then 80 lower each). A strip is lit
   when yellow with stddevs summing to 30 at most. The other rows are not read
   for their colour, which takes the background's over a bright sky (up to
   (95, 124, 154)); the Bag's highlighted item row runs under the party strip,
   yellow but with text over it (stddevs summing to 178), and does not light
   it. With none lit, Main_menu.party_cursor reads the other cards. *)

type t = Party of int | Row of int

let bag_row = 0
let rows = 6
let party : Switch.Native_box.t = { x = 250; y = 175; w = 80; h = 25 }
let row_step = 80
let first_row : Switch.Native_box.t = { x = 1700; y = 265; w = 80; h = 30 }
let max_spread = 30.

let strips =
  ("sv.menu_rows.party", Party 0, party)
  :: List.init rows (fun i ->
         ( Printf.sprintf "sv.menu_rows.row%d" i,
           Row i,
           Switch.Native_box.shifted ~dy:(i * row_step) first_row ))

let probes ~picture =
  List.concat_map
    (fun (id, _, box) -> Switch.Box_color.probe ~picture ~id box)
    strips
  @ Main_menu.party_probes ~picture

let lit m id =
  match Switch.Box_color.read m id with
  | Some s ->
      Menu_colors.yellow s && Switch.Solid_color.sum s.stddev <= max_spread
  | None -> false

let read m =
  match List.filter (fun (id, _, _) -> lit m id) strips with
  | [ (_, place, _) ] -> Some place
  | [] -> Option.map (fun k -> Party k) (Main_menu.party_cursor m)
  | _ -> None
