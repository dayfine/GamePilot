type column = Left | Mid | Right

let visible_rows = 7
let row_top = 227
let row_step = 88

(* Measured on Shield console B (2026-12-02): lavender top-left is
   (181, 170, 255), sd 1; the selected row's black bar spans y = 227 + i*88
   for h = 70, with bright white selected value text (> 10% share vs 0%). *)
let header_margin : Switch.Native_box.t = { x = 350; y = 90; w = 200; h = 80 }
let header_id = "swsh.options_purple"
let row_bar_id i = Printf.sprintf "swsh.options_bar%d" i
let col_id i tag = Printf.sprintf "swsh.options_r%d_%s" i tag
let row_inset_y = 10
let row_height = 50
let row_bar_x = 900
let row_bar_w = 500

let row_bar_box i : Switch.Native_box.t =
  {
    x = row_bar_x;
    y = row_top + (i * row_step) + row_inset_y;
    w = row_bar_w;
    h = row_height;
  }

let col_box i ~x ~w : Switch.Native_box.t =
  { x; y = row_top + (i * row_step) + row_inset_y; w; h = row_height }

type col_span = { tag : string; x : int; w : int }

let col_spans =
  [
    { tag = "left"; x = 800; w = 250 };
    { tag = "mid"; x = 1050; w = 190 };
    { tag = "right"; x = 1240; w = 310 };
  ]

let white_lo = 200
let white_hi = 255

let white : Wire.color_range =
  { min = (white_lo, white_lo, white_lo); max = (white_hi, white_hi, white_hi) }

let count_probe ~picture id area =
  Option.map
    (fun box ->
      Wire.color_count_probe ~id ~box ~delivery:Every ~min:white.min
        ~max:white.max)
    (Switch.Native_box.probe_box ~picture area)

let row_probes ~picture i =
  Switch.Box_color.probe ~picture ~id:(row_bar_id i) (row_bar_box i)
  @ List.filter_map
      (fun { tag; x; w } ->
        count_probe ~picture (col_id i tag) (col_box i ~x ~w))
      col_spans

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:header_id header_margin
  @ List.concat_map (row_probes ~picture) (List.init visible_rows Fun.id)

type purple_bounds = {
  red_lo : float;
  red_hi : float;
  green_lo : float;
  green_hi : float;
  blue_lo : float;
  max_spread : float;
}

let purple =
  {
    red_lo = 140.;
    red_hi = 220.;
    green_lo = 130.;
    green_hi = 210.;
    blue_lo = 210.;
    max_spread = 20.;
  }

let is_purple (s : Switch.Solid_color.stats) =
  s.mean.r >= purple.red_lo && s.mean.r <= purple.red_hi
  && s.mean.g >= purple.green_lo
  && s.mean.g <= purple.green_hi
  && s.mean.b >= purple.blue_lo
  && Switch.Solid_color.sum s.stddev <= purple.max_spread

let shown m =
  match Switch.Solid_color.stats m header_id with
  | Some s -> is_purple s
  | None -> false

let max_bar_channel = 55.

let is_dark_bar (s : Switch.Solid_color.stats) =
  s.mean.r <= max_bar_channel
  && s.mean.g <= max_bar_channel
  && s.mean.b <= max_bar_channel

let selected_row m =
  if not (shown m) then None
  else
    List.init visible_rows Fun.id
    |> List.find_opt (fun i ->
           match Switch.Solid_color.stats m (row_bar_id i) with
           | Some s -> is_dark_bar s
           | None -> false)

let min_white_share = 0.03

let share m i tag =
  Option.value ~default:0. (Switch.Color_share.read m (col_id i tag))

let selected_column m i =
  let left = share m i "left" in
  let mid = share m i "mid" in
  let right = share m i "right" in
  let best = max left (max mid right) in
  if best < min_white_share then None
  else if right >= left && right >= mid then Some Right
  else if mid >= left then Some Mid
  else Some Left
