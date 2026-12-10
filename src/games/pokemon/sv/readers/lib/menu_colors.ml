type range = { lo : float; hi : float }

let between r v = v >= r.lo && v <= r.hi
let yellow_red_min = 200.
let yellow_green = { lo = 150.; hi = 250. }
let yellow_blue_max = 80.

let yellow (s : Switch.Solid_color.stats) =
  s.mean.r >= yellow_red_min
  && between yellow_green s.mean.g
  && s.mean.b <= yellow_blue_max

let dark_max = 110.
let dark_blue_over_red = 20.

let dark_blue (s : Switch.Solid_color.stats) =
  s.mean.r < dark_max && s.mean.g < dark_max && s.mean.b < dark_max
  && s.mean.b >= s.mean.r +. dark_blue_over_red

let grey_min = 200.
let grey_max_spread = 30.

let light_grey (s : Switch.Solid_color.stats) =
  s.mean.r >= grey_min && s.mean.g >= grey_min && s.mean.b >= grey_min
  && Switch.Solid_color.sum s.stddev <= grey_max_spread

let slate_max = 110.
let slate_max_spread = 40.
let slate_blue_red_gap = 60.

let slate (s : Switch.Solid_color.stats) =
  s.mean.r < slate_max && s.mean.g < slate_max && s.mean.b < slate_max
  && Float.abs (s.mean.b -. s.mean.r) <= slate_blue_red_gap
  && Switch.Solid_color.sum s.stddev <= slate_max_spread

let panel_max = 170.

let through_panel (s : Switch.Solid_color.stats) =
  s.mean.r <= panel_max && s.mean.g <= panel_max && s.mean.b <= panel_max

type row = Lit | Dark | Other

let row_with ~dark s = if yellow s then Lit else if dark s then Dark else Other
let row = row_with ~dark:dark_blue

let only_lit rows =
  let lit = List.filter (fun r -> r = Lit) rows in
  if List.mem Other rows || List.length lit <> 1 then None
  else
    List.find_map
      (fun (i, r) -> if r = Lit then Some i else None)
      (List.mapi (fun i r -> (i, r)) rows)

let lit_among ~dark stats = only_lit (List.map (row_with ~dark) stats)
