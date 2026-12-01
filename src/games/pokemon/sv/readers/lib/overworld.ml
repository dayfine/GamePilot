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

let shown m =
  match Effects.probe m ball_id with
  | Some (Wire.Color_count { fraction; _ }) -> fraction >= min_fraction
  | _ -> false
