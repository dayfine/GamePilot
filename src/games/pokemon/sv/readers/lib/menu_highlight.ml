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

(* Sand, orange rocks, a sunset sky, a Team Star banner and the Mart's
   highlighted row are yellow enough for the lead's strip, so where the lead's
   card was probed it decides, as {!Main_menu.party_card} reads it: its corner,
   the name's dark letters and the HP bar. A wire log recorded before those
   boxes were probed reads the strip alone, as it did. *)
let lead_lit m s =
  match Main_menu.party_card m 0 with
  | Some lit -> lit
  | None ->
      Menu_colors.yellow s
      && (Switch.Solid_color.sum s.stddev <= max_spread
         || s.mean.b <= max_text_blue)

let read_holds m id check =
  Option.fold ~none:false ~some:check (Switch.Box_color.read m id)

(* The menu has one highlight: rows 0 and 1, the panel's in the tutorial's
   list and the full one, read through the panel but for the highlighted one,
   and never yellow. Sand or a fire behind the list with no menu lights them
   together. *)
let panel_rows = 2

let lone_row m id =
  let others =
    List.filter
      (fun (other, _) -> other <> id)
      (List.filteri (fun i _ -> i < panel_rows) row_strips)
  in
  List.for_all
    (fun (other, _) -> not (read_holds m other Menu_colors.yellow))
    others
  && List.exists
       (fun (other, _) -> read_holds m other Menu_colors.through_panel)
       others

let lit m (id, _) =
  match Switch.Box_color.read m id with
  | None -> false
  | Some s when id = party_id -> lead_lit m s
  | Some s ->
      Menu_colors.yellow s
      && Switch.Solid_color.sum s.stddev <= max_spread
      && lone_row m id

let on_lead_card m = lit m (party_id, party)

let shown m =
  List.exists (lit m) strips || Option.is_some (Main_menu.party_cursor m)
