let rows = 2
let options_row = 0
let save_row = 1
let row_step = 80
let strip : Frame_pixels.t = { x = 1700; y = 265; w = 80; h = 30 }
let strip_id i = Printf.sprintf "sv.main_menu_row%d" i
let strip_box i : Frame_pixels.t = { strip with y = strip.y + (i * row_step) }

let probes ~picture =
  List.filter_map
    (fun i -> Frame_pixels.stats_probe ~picture (strip_id i) (strip_box i))
    (List.init rows Fun.id)

let cursor m =
  let stats =
    List.filter_map (Switch.Solid_color.stats m) (List.init rows strip_id)
  in
  if List.length stats = rows then
    Menu_colors.lit_among ~dark:Menu_colors.slate stats
  else None
