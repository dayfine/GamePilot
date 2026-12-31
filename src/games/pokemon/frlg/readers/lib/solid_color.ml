type stats = Switch.Solid_color.stats = { mean : Wire.rgb; stddev : Wire.rgb }

let probe ~id box = Wire.color_stats_probe ~id ~box ~delivery:Every
let read = Switch.Solid_color.stats
let holds = Switch.Solid_color.holds
let sum = Switch.Solid_color.sum

let is_solid ~ratio ~max_distance ~max_stddev_sum =
  Switch.Solid_color.is_solid ~ratio ~max_distance ~max_stddev_sum

let is_white = Switch.Solid_color.is_white

let is_white_at ?min_sum ?max_stddev_sum m id =
  holds m id (fun s -> is_white ?min_sum ?max_stddev_sum s)

let is_grey ~min_sum ~max_sum ~max_stddev_sum =
  Switch.Solid_color.is_grey ~min_sum ~max_sum ~max_stddev_sum
