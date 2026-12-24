type mark = {
  x : float;
  y : float;
  w : float;
  h : float;
  solid : float;
  ring : float;
}

let probe_id = "sv.alert_mark"

let whole_frame =
  Switch.Native_box.of_fractions
    { left = 0.; top = 0.; width = 1.; height = 1. }

(* The probe reads its ranges as OpenCV's 8-bit HSV, so each range is written
   0xffHHSSVV: hue 0..179 (degrees over 2), saturation and value 0..255. The
   mark is hue 166 to 179 (its pixels measure 172 to 174), saturation 90 to 195
   (136) and value 160 or more (221, down to about 165 for a mark in the shade
   or a far one blended with dark rock); its outline is white, saturation 60 or
   less and value 195 or more at any hue. *)
let mark_colour =
  Switch.Find_probe.filter { min = 0xffa65aa0; max = 0xffb3c3ff }

let white = Switch.Find_probe.filter { min = 0xff0000c3; max = 0xffb33cff }

(* The dot under the far bar is 60 pixels; the bar itself 300 and more. *)
let min_area = 40.

(* The outline is 4 to 6 pixels wide. *)
let ring_px = 6.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id whole_frame
    (Wire.Blob_find.params ~hsv:true ~ground:([ white ], ring_px)
       ~filters:[ mark_colour ] ~min_area ())

(* The bar is 3.3 to 3.7 times as tall as wide; the player's red pack and
   jacket read as wider or ragged shapes. *)
let min_aspect = 2.2
let max_aspect = 6.5

(* The farthest bar seen is 8 pixels by 31. *)
let min_width = 7.
let min_height = 27.

(* Over the test frames and their colour shifts a bar fills 0.65 of its box or
   more with a ring 0.58 white or more. What comes nearest without being one
   (the pack against the white jacket, a companion's red) is either less solid,
   0.61, or less ringed, 0.45. *)
let min_solid = 0.63
let min_ring = 0.5
let half = 0.5

(* The frame's width in the probe's pixels. A shape the frame's side cuts is
   not judged: the pack's strap at the left edge reads as a bar. *)
let frame_width = 1920.

(* The player's red pack, in the middle of the walking view and low, passes
   for a ringed bar on some run frames, so a walk turned from a mark that was
   not there. A mark stands over a Pokémon's head and is not read this low in
   the middle: the lowest mark middle seen there is y 546, a Pokémon touching
   the player. The box is where the pack's hits fall (x 850 to 1040, y 580 and
   more), widened a little either side. *)
let pack_left = 840.
let pack_right = 1080.
let pack_top = 580.

let on_pack (b : Wire.Blob_find.blob) =
  let cx = b.x +. (b.w *. half) and cy = b.y +. (b.h *. half) in
  cx >= pack_left && cx <= pack_right && cy >= pack_top

let is_bar (b : Wire.Blob_find.blob) =
  b.x > 0.
  && (not (on_pack b))
  && b.x +. b.w < frame_width
  && b.w >= min_width && b.h >= min_height
  && b.h /. b.w >= min_aspect
  && b.h /. b.w <= max_aspect
  && b.fill >= min_solid
  && Option.fold ~none:false ~some:(fun r -> r >= min_ring) b.ground

let mark_of (b : Wire.Blob_find.blob) =
  {
    x = b.x;
    y = b.y;
    w = b.w;
    h = b.h;
    solid = b.fill;
    ring = Option.value ~default:0. b.ground;
  }

let centre m = (m.x +. (m.w *. half), m.y +. (m.h *. half))

let marks m =
  Switch.Find_probe.read m probe_id
  |> List.filter is_bar |> List.map mark_of
  |> List.sort (fun a b -> compare b.h a.h)
