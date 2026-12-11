let top_id = "sv.talk_menu.top"
let second_id = "sv.talk_menu.second"

(* The top row right of its text (about (255, 208, 0) when lit) and the row 80
   lower (about (231, 236, 236)). *)
let top_row : Switch.Native_box.t = { x = 1660; y = 545; w = 70; h = 30 }
let row_step = 80

let boxes =
  [
    (top_id, top_row);
    (second_id, Switch.Native_box.shifted ~dy:row_step top_row);
  ]

let probes ~picture =
  List.concat_map
    (fun (id, box) -> Switch.Box_color.probe ~picture ~id box)
    boxes

let max_spread = 30.
let spread (s : Switch.Solid_color.stats) = Switch.Solid_color.sum s.stddev
let lit s = Menu_colors.yellow s && spread s <= max_spread
let holds m id test = Switch.Solid_color.holds m id test

let on_top_row m =
  holds m top_id lit && holds m second_id Menu_colors.light_grey
