type t = Fly_menu | Destination_menu | No_menu

let middle_id = "sv.map_place_menu_middle"
let top_id = "sv.map_place_menu_top"
let bottom_id = "sv.map_place_menu_bottom"
let bar_id = "sv.map_place_menu_bar"
let under_bar_id = "sv.map_place_menu_under_bar"

let middle =
  Switch.Native_box.of_fractions
    { left = 0.523; top = 0.680; width = 0.080; height = 0.010 }

let top =
  Switch.Native_box.of_fractions
    { left = 0.523; top = 0.670; width = 0.080; height = 0.020 }

let bottom =
  Switch.Native_box.of_fractions
    { left = 0.523; top = 0.744; width = 0.080; height = 0.020 }

(* The bar on the menu's first row, above the row's text, and the menu's white
   just under the bar. *)
let bar =
  Switch.Native_box.of_fractions
    { left = 0.531; top = 0.546; width = 0.146; height = 0.010 }

let under_bar =
  Switch.Native_box.of_fractions
    { left = 0.531; top = 0.622; width = 0.146; height = 0.010 }

(* The bar is drawn at (254, 208, 0); the range leaves room for a capture
   card's colours. *)
let yellow : Wire.color_range =
  let red_lo = 210 and green_lo = 165 in
  let red_hi = 255 and green_hi = 245 and blue_hi = 90 in
  { min = (red_lo, green_lo, 0); max = (red_hi, green_hi, blue_hi) }

let yellow_probe ~picture id box =
  Option.to_list
    (Option.map
       (fun box ->
         Wire.color_count_probe ~id ~box ~delivery:Every ~min:yellow.min
           ~max:yellow.max)
       (Switch.Native_box.probe_box ~picture box))

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:middle_id middle
  @ Switch.Box_color.probe ~picture ~id:top_id top
  @ Switch.Box_color.probe ~picture ~id:bottom_id bottom
  @ yellow_probe ~picture bar_id bar
  @ yellow_probe ~picture under_bar_id under_bar

(* The menu's translucent background is over 640; the fork takes 500. *)
let min_rgb_sum = 580.
let max_stddev_sum = 25.

let white m id =
  match Switch.Box_color.read m id with
  | None -> false
  | Some s -> Switch.Box_color.is_white ~min_sum:min_rgb_sum ~max_stddev_sum s

(* The share of a box a bar fills, and the share of it that may still be found
   outside the bar. *)
let filled = 0.9
let empty = 0.1

let on_first_row m =
  match
    (Switch.Color_share.read m bar_id, Switch.Color_share.read m under_bar_id)
  with
  | Some bar, Some under -> bar >= filled && under <= empty
  | _ -> false

let read m =
  let bottom_white = white m bottom_id in
  if not (on_first_row m) then No_menu
  else if white m middle_id && bottom_white then Fly_menu
  else if white m top_id && not bottom_white then Destination_menu
  else No_menu
