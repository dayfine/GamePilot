(* A highlight is a yellow bar, read on a strip near its end: the lead card's
   (x 250 to 330, y 175 to 200) and each row's (x 1700 to 1780, y 265 to 295,
   then 80 lower each). A row's strip is lit when solid yellow, no other row
   yellow and one read through the panel; the lead's when its whole card reads
   lit. The Bag's highlighted item row runs under the party strip with text
   over it (stddevs summing to 178) and does not light it. With none lit,
   Main_menu.party_cursor reads the other cards. *)

type t = Party of int | Row of int

let bag_row = 0
let rows = 6
let party : Switch.Native_box.t = { x = 250; y = 175; w = 80; h = 25 }
let row_step = 80
let first_row : Switch.Native_box.t = { x = 1700; y = 265; w = 80; h = 30 }
let max_spread = 30.
let party_id = "sv.menu_rows.party"

let strips =
  (party_id, Party 0, party)
  :: List.init rows (fun i ->
         ( Printf.sprintf "sv.menu_rows.row%d" i,
           Row i,
           Switch.Native_box.shifted ~dy:(i * row_step) first_row ))

let probes ~picture =
  List.concat_map
    (fun (id, _, box) -> Switch.Box_color.probe ~picture ~id box)
    strips
  @ Main_menu.party_probes ~picture

(* Sand under the lead's card lights its strip alone: where the lead's card
   was probed it decides ({!Main_menu.party_card}, Menu_highlight's rule); a
   wire log recorded before its other boxes were probed reads the strip. *)
let solid_yellow s =
  Menu_colors.yellow s && Switch.Solid_color.sum s.stddev <= max_spread

let lead_lit m s =
  Option.value ~default:(solid_yellow s) (Main_menu.party_card m 0)

let read_holds m id check =
  Option.fold ~none:false ~some:check (Switch.Box_color.read m id)

(* The menu has one highlight: the other rows read through the panel and are
   never yellow. Sand, a fire or a Team Star banner behind the list with no
   menu lights two rows or more together, some past the spread limit, and the
   rest read bright. *)
let lone_row m id =
  let others =
    List.filter
      (fun (other, place, _) -> other <> id && place <> Party 0)
      strips
  in
  List.for_all
    (fun (other, _, _) -> not (read_holds m other Menu_colors.yellow))
    others
  && List.exists
       (fun (other, _, _) -> read_holds m other Menu_colors.through_panel)
       others

let lit m id =
  match Switch.Box_color.read m id with
  | Some s when id = party_id -> lead_lit m s
  | Some s -> solid_yellow s && lone_row m id
  | None -> false

let read m =
  match List.filter (fun (id, _, _) -> lit m id) strips with
  | [ (_, place, _) ] -> Some place
  | [] -> Option.map (fun k -> Party k) (Main_menu.party_cursor m)
  | _ -> None
