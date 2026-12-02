let language_columns = 2
let language_rows = 5
let look_columns = 4
let look_rows = 2
let bg_id = "swsh.ng.bg"
let confirm_yes_id = "swsh.ng.confirm_yes"
let lang_id idx = Printf.sprintf "swsh.ng.lang.%d" idx
let look_id look = Printf.sprintf "swsh.ng.look.%d" look
let bg_box : Switch.Native_box.t = { x = 96; y = 32; w = 192; h = 32 }

let confirm_yes_box : Switch.Native_box.t =
  { x = 1000; y = 480; w = 250; h = 9 }

type grid_layout = {
  x0 : int;
  x_step : int;
  y0 : int;
  y_step : int;
  w : int;
  h : int;
}

type color_thresholds = {
  min_white : float;
  max_bg_stddev : float;
  min_mint_g : float;
  min_mint_g_minus_r : float;
  min_mint_b : float;
}

let lang_layout =
  { x0 = 420; x_step = 690; y0 = 151; y_step = 120; w = 380; h = 9 }

let look_layout =
  { x0 = 336; x_step = 340; y0 = 110; y_step = 340; w = 230; h = 9 }

let thresholds =
  {
    min_white = 240.;
    max_bg_stddev = 10.;
    min_mint_g = 175.;
    min_mint_g_minus_r = 65.;
    min_mint_b = 110.;
  }

let cell_box (g : grid_layout) ~col ~row : Switch.Native_box.t =
  { x = g.x0 + (col * g.x_step); y = g.y0 + (row * g.y_step); w = g.w; h = g.h }

let lang_boxes =
  List.init (language_columns * language_rows) (fun idx ->
      let col = idx / language_rows and row = idx mod language_rows in
      (lang_id idx, cell_box lang_layout ~col ~row))

let look_boxes =
  List.init (look_columns * look_rows) (fun i ->
      let look = i + 1
      and row = i / look_columns
      and col = i mod look_columns in
      (look_id look, cell_box look_layout ~col ~row))

let probes ~picture =
  List.concat_map
    (fun (id, box) -> Switch.Box_color.probe ~picture ~id box)
    ([ (bg_id, bg_box); (confirm_yes_id, confirm_yes_box) ]
    @ lang_boxes @ look_boxes)

let white_bg m =
  match Switch.Box_color.read m bg_id with
  | Some { mean = { r; g; b }; stddev = { r = sr; g = sg; b = sb } } ->
      r >= thresholds.min_white && g >= thresholds.min_white
      && b >= thresholds.min_white
      && sr <= thresholds.max_bg_stddev
      && sg <= thresholds.max_bg_stddev
      && sb <= thresholds.max_bg_stddev
  | None -> false

let is_mint id m =
  match Switch.Box_color.read m id with
  | Some { mean = { r; g; b }; _ } ->
      g >= thresholds.min_mint_g
      && g -. r >= thresholds.min_mint_g_minus_r
      && b >= thresholds.min_mint_b
  | None -> false

let first_mint count mk_id m =
  let rec loop i =
    if i >= count then None
    else if is_mint (mk_id i) m then Some i
    else loop (i + 1)
  in
  loop 0

let language_slot m =
  if white_bg m then first_mint (language_columns * language_rows) lang_id m
  else None

let look_slot m =
  if white_bg m then
    Option.map
      (fun i -> i + 1)
      (first_mint (look_columns * look_rows) (fun i -> look_id (i + 1)) m)
  else None

let confirm_yes m = white_bg m && is_mint confirm_yes_id m
