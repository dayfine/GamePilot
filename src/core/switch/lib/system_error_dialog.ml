open Solid_color

let close_edge_id = "system_error.close_edge"
let details_edge_id = "system_error.details_edge"
let top_id = "system_error.top"
let bottom_id = "system_error.bottom"

(* The two buttons' top edges, the strip a little taller than the outline;
   the background boxes are FailedToConnectDetector's. *)
let edge_boxes : (string * Wire.box) list =
  [
    (close_edge_id, { x = 0.25; y = 0.594; w = 0.20; h = 0.020 });
    (details_edge_id, { x = 0.55; y = 0.594; w = 0.20; h = 0.020 });
  ]

let background_boxes : (string * Wire.box) list =
  [
    (top_id, { x = 0.10; y = 0.15; w = 0.80; h = 0.03 });
    (bottom_id, { x = 0.10; y = 0.84; w = 0.80; h = 0.04 });
  ]

(* The outline's cyan, as HOME's cursor reads it through its pulse. *)
type rgb_bounds = {
  r_min : int;
  g_min : int;
  b_min : int;
  r_max : int;
  g_max : int;
  b_max : int;
}

let cyan_rgb =
  { r_min = 0; g_min = 130; b_min = 180; r_max = 160; g_max = 255; b_max = 255 }

let cyan_min = (cyan_rgb.r_min, cyan_rgb.g_min, cyan_rgb.b_min)
let cyan_max = (cyan_rgb.r_max, cyan_rgb.g_max, cyan_rgb.b_max)

let probes ~picture =
  let clipped make (id, frame_box) =
    Option.map (make id) (Picture_box.clipped ~picture frame_box)
  in
  List.filter_map
    (clipped (fun id box ->
         Wire.color_count_probe ~id ~box ~delivery:Every ~min:cyan_min
           ~max:cyan_max))
    edge_boxes
  @ List.filter_map
      (clipped (fun id box -> Wire.color_stats_probe ~id ~box ~delivery:Every))
      background_boxes

type limits = {
  min_close_edge : float;
  max_details_edge : float;
  background_max_sum : float;
  max_flat_stddev : float;
  max_same_color : float;
}

(* Headroom on the error capture, shifted too (test_home_screen): the Close
   edge's cyan covers 0.33 at least against 0.2 (a lit HOME's tile art 0.08 at
   most), Details' 0 against 0.05 (the online check's full-width button 0.32
   at least); the background sums to 115 at most against 125 (a lit HOME 138
   at least), its stddev 3 at most against 10. *)
let lim =
  {
    min_close_edge = 0.2;
    max_details_edge = 0.05;
    background_max_sum = 125.;
    max_flat_stddev = 10.;
    max_same_color = 10.;
  }

let dark_flat s =
  sum s.mean <= lim.background_max_sum && sum s.stddev <= lim.max_flat_stddev

let shown m =
  match
    ( Color_share.read m close_edge_id,
      Color_share.read m details_edge_id,
      stats m top_id,
      stats m bottom_id )
  with
  | Some close, Some details, Some top, Some bottom ->
      close >= lim.min_close_edge
      && details <= lim.max_details_edge
      && dark_flat top && dark_flat bottom
      && distance top.mean bottom.mean <= lim.max_same_color
  | _ -> false
