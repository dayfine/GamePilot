type stats = { mean : Wire.rgb; stddev : Wire.rgb }

let stats m id =
  match Effects.probe m id with
  | Some (Wire.Color_stats { mean; stddev }) -> Some { mean; stddev }
  | _ -> None

let holds m id test = Option.fold ~none:false ~some:test (stats m id)
let sum (c : Wire.rgb) = c.r +. c.g +. c.b

let distance (a : Wire.rgb) (b : Wire.rgb) =
  let d x y = (x -. y) *. (x -. y) in
  Float.sqrt (d a.r b.r +. d a.g b.g +. d a.b b.b)

let solid_max_stddev = 10.
let white_max_distance = 0.08
let grey_max_distance = 0.1
let hue_min_sum = 100.
let white_min_sum = 500.
let channels = 3.
let third = 1. /. channels
let neutral : Wire.rgb = { r = third; g = third; b = third }

let ratio_distance (mean : Wire.rgb) (ratio : Wire.rgb) =
  let total = sum mean in
  if total <= 0. then Float.infinity
  else
    let shares : Wire.rgb =
      { r = mean.r /. total; g = mean.g /. total; b = mean.b /. total }
    in
    distance shares ratio

let is_solid ~ratio ~max_distance ?(max_stddev_sum = solid_max_stddev) s =
  sum s.stddev <= max_stddev_sum && ratio_distance s.mean ratio <= max_distance

let is_white ?(min_sum = white_min_sum) ?(max_stddev_sum = solid_max_stddev) s =
  sum s.mean >= min_sum
  && is_solid ~ratio:neutral ~max_distance:white_max_distance ~max_stddev_sum s

let is_grey ~min_sum ~max_sum ?(max_stddev_sum = solid_max_stddev) s =
  let total = sum s.mean in
  total >= min_sum && total <= max_sum
  && sum s.stddev <= max_stddev_sum
  && (total < hue_min_sum || ratio_distance s.mean neutral <= grey_max_distance)
