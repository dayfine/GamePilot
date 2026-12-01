let id = "sv.party_lead"
let strip : Frame_pixels.t = { x = 250; y = 175; w = 80; h = 25 }

let probes ~picture =
  Option.to_list (Frame_pixels.stats_probe ~picture id strip)

let lead_lit m =
  match Switch.Solid_color.stats m id with
  | None -> false
  | Some s ->
      Menu_colors.yellow s
      && Switch.Solid_color.sum s.stddev <= Switch.Solid_color.solid_max_stddev
