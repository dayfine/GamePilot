(* The list at the right: the highlighted row is a yellow bar, the other
   slate; a row is told by a strip near the bar's right end. *)

(* The party column at the left: six cards, 126 px apart. The card under the
   cursor is yellow, told by two strips both yellow: right of the Pokémon's
   name (x 250 to 330, y 175 to 200 on the lead's card) and in the corner under
   its level (x 555 to 585, y 232 to 252). Yellow ground or banners can light
   both, so the name's first letters, dark, and the HP bar's left end are read
   too. The game keeps the side the cursor was left on, and a save loads with
   it on the lead's card. *)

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
let party_letters : Switch.Native_box.t = { x = 102; y = 178; w = 40; h = 26 }
let party_bar : Switch.Native_box.t = { x = 110; y = 240; w = 16; h = 20 }
let party_name_id k = Printf.sprintf "sv.main_menu_party%d_name" k
let party_corner_id k = Printf.sprintf "sv.main_menu_party%d_corner" k
let party_letters_id k = Printf.sprintf "sv.main_menu_party%d_letters" k
let party_bar_id k = Printf.sprintf "sv.main_menu_party%d_bar" k

(* Card [k]'s four boxes, with their probe ids. *)
let party_boxes k =
  List.map
    (fun (id, box) -> (id, Switch.Native_box.shifted ~dy:(k * party_step) box))
    [
      (party_name_id k, party_name);
      (party_corner_id k, party_corner);
      (party_letters_id k, party_letters);
      (party_bar_id k, party_bar);
    ]

let party_probes ~picture =
  List.concat_map
    (fun (id, box) -> Switch.Box_color.probe ~picture ~id box)
    (List.concat_map party_boxes (List.init party_slots Fun.id))

(* The highlight's spread: about 3 on most cards, but 10 to 14 on the lead
   card over some backgrounds. The menu fading in reads 53. *)
let max_name_spread = 16.

(* A long name or the Pokémon's icon over the name strip spreads it far wider
   (170 seen) and darkens it: (213, 178, 20) under a Skeledirge's icon, its red
   192 and its blue 32 shifted as another capture card might show it. Its red
   stays high and its blue near the highlight's 0 (23 at most seen live); a
   card fading in reads blue 58 up. *)
let min_text_red = 180.
let max_text_blue = 45.

(* The corner under the level is bare card: spreads 7 to 12 seen. *)
let max_corner_spread = 30.

let name_lit (s : Switch.Solid_color.stats) =
  (Menu_colors.yellow s && Switch.Solid_color.sum s.stddev <= max_name_spread)
  || (s.mean.r >= min_text_red && s.mean.b <= max_text_blue)

let corner_lit (s : Switch.Solid_color.stats) =
  Menu_colors.yellow s && Switch.Solid_color.sum s.stddev <= max_corner_spread

(* The name's first letters, dark on the yellow: spreads 80 to 210, blue up to
   62 on a card fading in. A gym's banner edge spreads as wide but is bluish
   (130 up); the floor, sand and a Titan's back spread under 50. *)
let min_letters_spread = 60.
let max_letters_blue = 100.

let letters_lit (s : Switch.Solid_color.stats) =
  Switch.Solid_color.sum s.stddev >= min_letters_spread
  && s.mean.b <= max_letters_blue

(* The HP bar's left end, flat: green (about (34, 222, 31)), orange
   (253, 154, 1) under half HP, red under a fifth, or the dark olive track
   (80, 86, 50) of a fainted Pokémon; never the card's yellow. *)
type band = { lo : float; hi : float }
type hue = { r : band; g : band; b : band }

let bar_fills =
  [
    {
      r = { lo = 0.; hi = 130. };
      g = { lo = 150.; hi = 255. };
      b = { lo = 0.; hi = 100. };
    };
    {
      r = { lo = 200.; hi = 255. };
      g = { lo = 110.; hi = 180. };
      b = { lo = 0.; hi = 30. };
    };
    {
      r = { lo = 180.; hi = 255. };
      g = { lo = 0.; hi = 90. };
      b = { lo = 0.; hi = 90. };
    };
  ]

let bar_track = { lo = 60.; hi = 140. }
let track_blue_under_red = 15.
let max_bar_spread = 50.
let within band v = v >= band.lo && v <= band.hi
let in_hue (c : Wire.rgb) h = within h.r c.r && within h.g c.g && within h.b c.b

let track_colour (c : Wire.rgb) =
  within bar_track c.r && within bar_track c.g
  && c.b <= c.r -. track_blue_under_red

let bar_colour (c : Wire.rgb) =
  List.exists (in_hue c) bar_fills || track_colour c

let bar_lit (s : Switch.Solid_color.stats) =
  Switch.Solid_color.sum s.stddev <= max_bar_spread && bar_colour s.mean

let bar_track_shown (s : Switch.Solid_color.stats) =
  Switch.Solid_color.sum s.stddev <= max_bar_spread && track_colour s.mean

let party_fainted m k =
  Option.map bar_track_shown (Switch.Solid_color.stats m (party_bar_id k))

let card_lit m k =
  Switch.Solid_color.holds m (party_name_id k) name_lit
  && Switch.Solid_color.holds m (party_corner_id k) corner_lit
  && Switch.Solid_color.holds m (party_letters_id k) letters_lit
  && Switch.Solid_color.holds m (party_bar_id k) bar_lit

let party_card m k =
  let probed (id, _) = Option.is_some (Switch.Solid_color.stats m id) in
  if List.for_all probed (party_boxes k) then Some (card_lit m k) else None

(* Sand, orange rocks, a sunset sky, a Team Star banner and the Mart's
   highlighted row light the lead's name strip alone; the whole card does not. *)
let lead_card_lit m ~fallback s =
  Option.value ~default:(fallback s) (party_card m 0)

let read_holds m id check =
  Option.fold ~none:false ~some:check (Switch.Box_color.read m id)

(* Sand, a fire or a Team Star banner behind the list with no menu lights
   two rows or more together, some past a reader's spread limit, and the rest
   read bright. *)
let lone_highlight m ~others =
  (not (List.exists (fun id -> read_holds m id Menu_colors.yellow) others))
  && List.exists (fun id -> read_holds m id Menu_colors.through_panel) others

let party_cursor m =
  match List.filter (card_lit m) (List.init party_slots Fun.id) with
  | [ k ] -> Some k
  | _ -> None
