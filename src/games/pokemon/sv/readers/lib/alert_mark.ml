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
   mark is hue 166 to 179 (its median measures 169 to 176 over our run
   frames), saturation 90 to 185 (104 to 163) and value 160 or more (187 to 225;
   the darker pixels of a mark in the shade, or of a far one blended with dark
   rock, go down to about 170); its outline is white, saturation 60 or less and
   value 195 or more at any hue. *)
let mark_colour =
  Switch.Find_probe.filter { min = 0xffa65aa0; max = 0xffb3b9ff }

let white = Switch.Find_probe.filter { min = 0xff0000c3; max = 0xffb33cff }

(* The dot under the far bar is 60 pixels; the bar itself 300 and more. *)
let min_area = 40.

(* The outline is 4 to 6 pixels wide. *)
let ring_px = 6.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id whole_frame
    (Wire.Blob_find.params ~hsv:true ~ground:([ white ], ring_px)
       ~filters:[ mark_colour ] ~min_area ())

(* The bar reads 2.8 to 4.6 times as tall as wide over the test frames and
   their colour shifts; the player's red pack and jacket read as wider or ragged
   shapes. *)
let min_aspect = 2.2
let max_aspect = 6.5

(* The smallest bars read are 7 pixels wide, or 30 high. *)
let min_width = 7.
let min_height = 27.

(* Over the test's overworld frames and their colour shifts a bar fills 0.67 of
   its box or more with a ring 0.58 white or more. A far mark in a frame saved 640 wide sits at
   the limit: the weakest read are 0.64 solid or 0.50 ringed, and most of their
   shifted copies are missed. What comes nearest without being a mark, a strap of
   the player's pack against its white pocket, is 0.64 solid with a ring of 0.47,
   so neither limit has room to move. *)
let min_solid = 0.63
let min_ring = 0.5
let half = 0.5

(* The frame's width in the probe's pixels. A shape the frame's side cuts is
   not judged: the pack's strap at the left edge reads as a bar. *)
let frame_width = 1920.

(* The player's red pack, in the middle of the walking view and low, passes
   for a ringed bar on some run frames, so a walk turned from a mark that was
   not there. A mark stands over a Pokémon's head and is not read this low in
   the middle: the lowest mark middle seen there is y 576, a Pokémon touching
   the player. The box is where the pack's hits fall (x 850 to 1040, y 580 and
   more), widened a little either side. *)
let pack_left = 840.
let pack_right = 1080.
let pack_top = 580.

let on_pack (b : Wire.Blob_find.blob) =
  let cx = b.x +. (b.w *. half) and cy = b.y +. (b.h *. half) in
  cx >= pack_left && cx <= pack_right && cy >= pack_top

let bar_shaped (b : Wire.Blob_find.blob) =
  b.x > 0.
  && (not (on_pack b))
  && b.x +. b.w < frame_width
  && b.w >= min_width && b.h >= min_height
  && b.h /. b.w >= min_aspect
  && b.h /. b.w <= max_aspect

let ring_of (b : Wire.Blob_find.blob) = Option.value ~default:0. b.ground

let blob_likeness b =
  if bar_shaped b then Float.min (b.fill /. min_solid) (ring_of b /. min_ring)
  else 0.

let is_bar b = blob_likeness b >= 1.

let mark_of (b : Wire.Blob_find.blob) =
  { x = b.x; y = b.y; w = b.w; h = b.h; solid = b.fill; ring = ring_of b }

let centre m = (m.x +. (m.w *. half), m.y +. (m.h *. half))

let likeness m =
  Switch.Find_probe.read m probe_id
  |> List.fold_left (fun best b -> Float.max best (blob_likeness b)) 0.

let marks m =
  Switch.Find_probe.read m probe_id
  |> List.filter is_bar |> List.map mark_of
  |> List.sort (fun a b -> compare b.h a.h)
