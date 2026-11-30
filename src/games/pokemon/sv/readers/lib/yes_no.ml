let row_step = 80
let strip : Frame_pixels.t = { x = 1600; y = 622; w = 100; h = 30 }
let ids = [ "sv.yes_row"; "sv.no_row" ]

let probes ~picture =
  List.filter_map Fun.id
    (List.mapi
       (fun i id ->
         Frame_pixels.stats_probe ~picture id
           { strip with y = strip.y + (i * row_step) })
       ids)

let yes_highlighted m =
  let stats = List.filter_map (Switch.Solid_color.stats m) ids in
  if List.length stats <> List.length ids then None
  else
    Option.map
      (fun i -> i = 0)
      (Menu_colors.lit_among ~dark:Menu_colors.light_grey stats)
