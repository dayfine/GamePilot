type layout = {
  prefix : string;
  x : float;
  y : float;
  w : float;
  h : float;
  segments : int;
}

type thresholds = {
  min_chroma : float;
  min_brightness : float;
  max_stddev_sum : float;
}

(* Filled HP segments on Switch 1080p scaling clip 1px of the bar border,
   giving stddev sums up to ~216 on the rightmost segment while chroma stays
   55..150 (vs < 25 on empty grey segments). *)
let thresh : thresholds =
  { min_chroma = 35.; min_brightness = 115.; max_stddev_sum = 250. }

let seg_id bar idx = Printf.sprintf "%s%d" bar.prefix idx

let segment_probe bar seg_w idx =
  let x = bar.x +. (float_of_int idx *. seg_w) in
  let box = Game_pixels.box { x; y = bar.y; w = seg_w; h = bar.h } in
  Solid_color.probe ~id:(seg_id bar idx) box

let probes bar =
  let seg_w = bar.w /. float_of_int bar.segments in
  List.init bar.segments (segment_probe bar seg_w)

let rgb_chroma (c : Wire.rgb) =
  let max_c = Float.max c.r (Float.max c.g c.b) in
  let min_c = Float.min c.r (Float.min c.g c.b) in
  (max_c, max_c -. min_c)

let is_filled (s : Solid_color.stats) =
  let max_c, chroma = rgb_chroma s.mean in
  chroma >= thresh.min_chroma
  && max_c >= thresh.min_brightness
  && Solid_color.sum s.stddev <= thresh.max_stddev_sum

let ratio m bar =
  let rec loop idx seen filled =
    if idx >= bar.segments then
      if seen = 0 then None
      else Some (float_of_int filled /. float_of_int bar.segments)
    else
      match Solid_color.read m (seg_id bar idx) with
      | None -> loop (idx + 1) seen filled
      | Some s ->
          let filled = if is_filled s then filled + 1 else filled in
          loop (idx + 1) (seen + 1) filled
  in
  loop 0 0 0
