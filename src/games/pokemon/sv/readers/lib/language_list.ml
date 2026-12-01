let rows = 9
let first_row_top = 236
let row_step = 80
let strip : Switch.Native_box.t = { x = 1160; y = 24; w = 80; h = 35 }
let strip_id i = Printf.sprintf "sv.language_row%d" i
let label_id = "sv.language_label"
let list_area : Switch.Native_box.t = { x = 640; y = 230; w = 640; h = 730 }

let white : Wire.color_range =
  let lo = 200 and hi = 255 in
  { min = (lo, lo, lo); max = (hi, hi, hi) }

let label_template tag =
  Printf.sprintf "src/games/pokemon/sv/assets/new-game/language-%s.png" tag

let strip_box i : Switch.Native_box.t =
  { strip with y = first_row_top + (i * row_step) + strip.y }

let label_probe ~picture label =
  Option.map
    (fun box ->
      Wire.template_match_probe ~ink:white ~id:label_id ~box ~delivery:Every
        ~template:label ())
    (Switch.Native_box.probe_box ~picture list_area)

let probes ~picture ~label =
  Option.to_list (label_probe ~picture label)
  @ List.concat
      (List.init rows (fun i ->
           Switch.Box_color.probe ~picture ~id:(strip_id i) (strip_box i)))

let read_rows m =
  let read i = Switch.Solid_color.stats m (strip_id i) in
  let stats = List.filter_map read (List.init rows Fun.id) in
  if List.length stats = rows then Some (List.map Menu_colors.row stats)
  else None

let highlighted_row m = Option.bind (read_rows m) Menu_colors.only_lit
let max_label_score = 0.08
let frame_height = float_of_int Switch.Native_box.frame_height

let label_row m =
  match Effects.probe m label_id with
  | Some (Wire.Template_match { score; y; _ }) when score <= max_label_score ->
      let top = int_of_float (Float.round (y *. frame_height)) in
      let row = (top - first_row_top) / row_step in
      if top >= first_row_top && row < rows then Some row else None
  | _ -> None
