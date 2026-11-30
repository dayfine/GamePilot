type t = { x : int; y : int; w : int; h : int }

let frame_width = 1920.
let frame_height = 1080.

let box { x; y; w; h } : Wire.box =
  {
    x = float_of_int x /. frame_width;
    y = float_of_int y /. frame_height;
    w = float_of_int w /. frame_width;
    h = float_of_int h /. frame_height;
  }

let probe_box ~picture t = Switch.Picture_box.whole ~picture (box t)

let stats_probe ~picture id t =
  Option.map
    (fun box -> Wire.color_stats_probe ~id ~box ~delivery:Every)
    (probe_box ~picture t)
