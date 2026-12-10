(* The lead's strip reads about (246, 202, 0). {!Main_menu.cursor} also needs
   the other rows slate, which they are not over a bright background (the
   translucent panel reads up to (96, 131, 152) over the sky). *)

let party : Switch.Native_box.t = { x = 250; y = 175; w = 80; h = 25 }
let rows = 3
let party_id = "sv.menu_party"

let row_strips =
  List.init rows (fun i ->
      (Printf.sprintf "sv.menu_row%d" i, Main_menu.strip_box i))

let strips = (party_id, party) :: row_strips

let probes ~picture =
  List.concat_map
    (fun (id, box) -> Switch.Box_color.probe ~picture ~id box)
    strips
  @ Main_menu.party_probes ~picture

(* The highlight's spread: about 3 on most menus, but 10 to 14 on the lead
   party card over some backgrounds, where a tighter limit reads the open menu
   as shut. The menu fading in reads 53. *)
let max_spread = 16.

(* A long name or the Pokémon's icon over the lead party card's strip spreads
   it far wider (170 seen), but its blue stays near the highlight's 0. *)
let max_text_blue = 30.

let old_lead_strip (s : Switch.Solid_color.stats) =
  Menu_colors.yellow s
  && (Switch.Solid_color.sum s.stddev <= max_spread || s.mean.b <= max_text_blue)

(* Only rows 0 and 1 are compared: the tutorial's list has two rows, and row
   2's strip lies below its panel, over the field. *)
let panel_rows = 2

let others id =
  List.filteri (fun i _ -> i < panel_rows) row_strips
  |> List.map fst
  |> List.filter (fun other -> other <> id)

let lit m (id, _) =
  match Switch.Box_color.read m id with
  | None -> false
  | Some s when id = party_id ->
      Main_menu.lead_card_lit m ~fallback:old_lead_strip s
  | Some s ->
      Menu_colors.yellow s
      && Switch.Solid_color.sum s.stddev <= max_spread
      && Main_menu.lone_highlight m ~others:(others id)

let on_lead_card m = lit m (party_id, party)

let shown m =
  List.exists (lit m) strips || Option.is_some (Main_menu.party_cursor m)
