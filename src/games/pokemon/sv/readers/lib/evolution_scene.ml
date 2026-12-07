type t = Before | Lit | Not_shown

let probes ~picture =
  Battle_party_menu.probes ~picture @ Battle_menu.probes ~picture

let left_rows = 6
let right_rows = 2
let min_left = 5

type cyan_range = {
  red_max : float;
  green_min : float;
  blue_min : float;
  green_over_red : float;
}

let cyan_range =
  { red_max = 150.; green_min = 185.; blue_min = 215.; green_over_red = 100. }

let cyan (c : Wire.rgb) =
  let r = cyan_range in
  c.r <= r.red_max && c.g >= r.green_min && c.b >= r.blue_min
  && c.g -. c.r >= r.green_over_red

let lavender_min = 140.
let lavender_blue_min = 190.

let lavender (c : Wire.rgb) =
  c.r >= lavender_min && c.g >= lavender_min && c.b >= lavender_blue_min

let lit_red_min = 150.
let lit_green_min = 215.
let lit (c : Wire.rgb) = c.r >= lit_red_min && c.g >= lit_green_min
let warm_red_min = 200.
let warm (c : Wire.rgb) = c.r >= warm_red_min

let means m ids =
  List.filter_map
    (fun id ->
      Option.map
        (fun (s : Switch.Solid_color.stats) -> s.mean)
        (Switch.Solid_color.stats m id))
    ids

let count f l = List.length (List.filter f l)

let read m =
  let left = means m (List.init left_rows Battle_party_menu.row_id) in
  let right = means m (List.init right_rows Battle_menu.row_id) in
  let both_right f = List.length right = right_rows && List.for_all f right in
  if count cyan left >= min_left && both_right lavender then Before
  else if count lit left >= min_left && both_right warm then Lit
  else Not_shown
