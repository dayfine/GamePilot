type t = Fly_menu | Destination_menu | No_menu

let middle_id = "sv.map_place_menu_middle"
let top_id = "sv.map_place_menu_top"
let bottom_id = "sv.map_place_menu_bottom"

let middle =
  Switch.Native_box.of_fractions
    { left = 0.523; top = 0.680; width = 0.080; height = 0.010 }

let top =
  Switch.Native_box.of_fractions
    { left = 0.523; top = 0.670; width = 0.080; height = 0.020 }

let bottom =
  Switch.Native_box.of_fractions
    { left = 0.523; top = 0.744; width = 0.080; height = 0.020 }

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:middle_id middle
  @ Switch.Box_color.probe ~picture ~id:top_id top
  @ Switch.Box_color.probe ~picture ~id:bottom_id bottom

(* The menu's translucent background is over 640. A river's light grey bed
   stays below the limit in the strips a menu needs, or is less plain than a
   menu. From 590 on, a white map may lose its bottom strip only, and read as
   the menu with no Fly here. The fork takes 500. *)
let min_rgb_sum = 580.
let max_stddev_sum = 25.

let white m id =
  match Switch.Box_color.read m id with
  | None -> false
  | Some s -> Switch.Box_color.is_white ~min_sum:min_rgb_sum ~max_stddev_sum s

let read m =
  let bottom_white = white m bottom_id in
  if white m middle_id && bottom_white then Fly_menu
  else if white m top_id && not bottom_white then Destination_menu
  else No_menu
