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
let max_fraction = 0.35
let max_red_green_gap = 55.0

let is_yellow = function
  | Some { Wire.r; g; _ } -> r -. g <= max_red_green_gap
  | None -> true

let shown (m : Effects.measurements) =
  match List.assoc_opt ball_id m.probes with
  | Some (Wire.Color_count { fraction; mean }) ->
      fraction >= min_fraction && fraction <= max_fraction && is_yellow mean
  | _ -> false
