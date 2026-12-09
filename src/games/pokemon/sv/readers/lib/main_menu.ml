(* The list at the right: the highlighted row is a yellow bar, the other
   slate; a row is told by a strip near the bar's right end. *)

(* The party column at the left: six cards, 126 px apart. The card under the
   cursor is yellow, told by two strips both yellow: right of the Pokémon's
   name (x 250 to 330, y 175 to 200 on the lead's card) and in the corner under
   its level (x 555 to 585, y 232 to 252). The overworld's own yellow (a sign,
   a painted stripe) lights one strip but not both; a Pokémon Center's yellow
   floor lights both, a miss the test keeps. The game keeps the side the
   cursor was left on, and a save loads with it on the lead's card. *)

let rows = 2
let options_row = 0
let save_row = 1
let row_step = 80
let strip : Switch.Native_box.t = { x = 1700; y = 265; w = 80; h = 30 }
let strip_id i = Printf.sprintf "sv.main_menu_row%d" i

let strip_box i : Switch.Native_box.t =
  { strip with y = strip.y + (i * row_step) }

let probes ~picture =
  List.concat_map
    (fun i -> Switch.Box_color.probe ~picture ~id:(strip_id i) (strip_box i))
    (List.init rows Fun.id)

let cursor m =
  let stats =
    List.filter_map (Switch.Solid_color.stats m) (List.init rows strip_id)
  in
  if List.length stats = rows then
    Menu_colors.lit_among ~dark:Menu_colors.slate stats
  else None

(* The party column: the fork's left arrow's rows, 0.116482 of the height
   apart (126 px at 1080p). *)
let party_slots = 6
let party_step = 126
let party_name : Switch.Native_box.t = { x = 250; y = 175; w = 80; h = 25 }
let party_corner : Switch.Native_box.t = { x = 555; y = 232; w = 30; h = 20 }
let party_name_id k = Printf.sprintf "sv.main_menu_party%d_name" k
let party_corner_id k = Printf.sprintf "sv.main_menu_party%d_corner" k

let party_name_box k : Switch.Native_box.t =
  Switch.Native_box.shifted ~dy:(k * party_step) party_name

let party_corner_box k : Switch.Native_box.t =
  Switch.Native_box.shifted ~dy:(k * party_step) party_corner

let party_probes ~picture =
  List.concat_map
    (fun k ->
      Switch.Box_color.probe ~picture ~id:(party_name_id k) (party_name_box k)
      @ Switch.Box_color.probe ~picture ~id:(party_corner_id k)
          (party_corner_box k))
    (List.init party_slots Fun.id)

(* The highlight's spread: about 3 on most cards, but 10 to 14 on the lead
   card over some backgrounds. The menu fading in reads 53. *)
let max_name_spread = 16.

(* A long name or the Pokémon's icon over the name strip spreads it far wider
   (170 seen), but its blue stays near the highlight's 0. *)
let max_text_blue = 30.

(* The corner under the level is bare card: spreads 7 to 12 seen. *)
let max_corner_spread = 30.

let name_lit (s : Switch.Solid_color.stats) =
  Menu_colors.yellow s
  && (Switch.Solid_color.sum s.stddev <= max_name_spread
     || s.mean.b <= max_text_blue)

let corner_lit (s : Switch.Solid_color.stats) =
  Menu_colors.yellow s && Switch.Solid_color.sum s.stddev <= max_corner_spread

let card_lit m k =
  Switch.Solid_color.holds m (party_name_id k) name_lit
  && Switch.Solid_color.holds m (party_corner_id k) corner_lit

let party_cursor m =
  match List.filter (card_lit m) (List.init party_slots Fun.id) with
  | [ k ] -> Some k
  | _ -> None
