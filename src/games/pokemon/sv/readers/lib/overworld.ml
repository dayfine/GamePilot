let ball : Switch.Native_box.t = { x = 1709; y = 864; w = 57; h = 65 }
let ball_id = "sv.overworld_ball"

let yellow : Wire.color_range =
  let lo = 160 and full = 255 and blue_max = 31 in
  { min = (lo, lo, 0); max = (full, full, blue_max) }

let probes ~picture =
  Option.to_list
    (Option.map
       (fun box ->
         Wire.color_count_probe ~id:ball_id ~box ~delivery:Every ~min:yellow.min
           ~max:yellow.max)
       (Switch.Native_box.probe_box ~picture ball))

let min_fraction = 0.05
let max_fraction = 0.28

let shown m =
  match Switch.Color_share.read m ball_id with
  | Some share -> share >= min_fraction && share <= max_fraction
  | None -> false
