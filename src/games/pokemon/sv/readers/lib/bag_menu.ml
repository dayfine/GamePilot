type t = Closed | Open | Row2_selected

let header_id = "sv.bag.header"
let row2_id = "sv.bag.row2"
let header_box : Switch.Native_box.t = { x = 600; y = 15; w = 300; h = 35 }
let row2_box : Switch.Native_box.t = { x = 650; y = 355; w = 350; h = 45 }

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:header_id header_box
  @ Switch.Box_color.probe ~picture ~id:row2_id row2_box

let header_r_min = 195.
let header_g_min = 80.
let header_g_max = 145.
let header_b_max = 45.
let violet_r_min = 115.
let violet_r_max = 185.
let violet_g_min = 30.
let violet_g_max = 95.
let violet_b_min = 190.

let is_scarlet_header (s : Switch.Solid_color.stats) =
  s.mean.r >= header_r_min && s.mean.g >= header_g_min
  && s.mean.g <= header_g_max && s.mean.b <= header_b_max

let is_violet_header (s : Switch.Solid_color.stats) =
  s.mean.r >= violet_r_min && s.mean.r <= violet_r_max
  && s.mean.g >= violet_g_min && s.mean.g <= violet_g_max
  && s.mean.b >= violet_b_min

let is_bag_header s = is_scarlet_header s || is_violet_header s
let yellow_r_min = 200.
let yellow_g_min = 165.
let yellow_b_max = 50.

let is_row_selected (s : Switch.Solid_color.stats) =
  s.mean.r >= yellow_r_min && s.mean.g >= yellow_g_min
  && s.mean.b <= yellow_b_max

let read m =
  match Switch.Solid_color.stats m header_id with
  | Some h when is_bag_header h -> (
      match Switch.Solid_color.stats m row2_id with
      | Some r when is_row_selected r -> Row2_selected
      | _ -> Open)
  | _ -> Closed
