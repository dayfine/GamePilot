let party : Switch.Native_box.t = { x = 250; y = 175; w = 80; h = 25 }
let rows = 3

let strips =
  ("sv.menu_party", party)
  :: List.init rows (fun i ->
         (Printf.sprintf "sv.menu_row%d" i, Main_menu.strip_box i))

let probes ~picture =
  List.concat_map
    (fun (id, box) -> Switch.Box_color.probe ~picture ~id box)
    strips

(* The highlight's spread: about 3 on Paldea's menus, but 10 to 14 on the lead
   party card at Blueberry Academy (02.15's end, console A, 2026-12-05: the save
   read the open menu as shut and closed it with its next X) and after Arven's
   battle (01.09, where the save waited 22 s for a quieter frame). The menu
   fading in reads 53. *)
let max_spread = 16.

let lit m (id, _) =
  match Switch.Box_color.read m id with
  | None -> false
  | Some s ->
      Menu_colors.yellow s && Switch.Solid_color.sum s.stddev <= max_spread

let shown m = List.exists (lit m) strips
