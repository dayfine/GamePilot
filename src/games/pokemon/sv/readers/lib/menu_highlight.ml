let party : Switch.Native_box.t = { x = 250; y = 175; w = 80; h = 25 }
let first_row : Switch.Native_box.t = { x = 1700; y = 265; w = 80; h = 30 }
let row_step = 80
let rows = 3

let strips =
  ("sv.menu_party", party)
  :: List.init rows (fun i ->
         ( Printf.sprintf "sv.menu_row%d" i,
           { first_row with y = first_row.y + (i * row_step) } ))

let probes ~picture =
  List.concat_map
    (fun (id, box) -> Switch.Box_color.probe ~picture ~id box)
    strips

let lit m (id, _) =
  match Switch.Box_color.read m id with
  | None -> false
  | Some s ->
      Menu_colors.yellow s
      && Switch.Solid_color.sum s.stddev <= Switch.Solid_color.solid_max_stddev

let shown m = List.exists (lit m) strips
