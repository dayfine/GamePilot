type mark = {
  x : float;
  y : float;
  w : float;
  h : float;
  solid : float;
  ring : float;
}

let probe_id = "sv.curious_mark"

let whole_frame =
  Switch.Native_box.of_fractions
    { left = 0.; top = 0.; width = 1.; height = 1. }

(* Ranges as OpenCV's 8-bit HSV, written 0xffHHSSVV as {!Alert_mark}'s. The
   mark's green measures hue 48 to 60, saturation 100 to 220 and value 133 to
   204 on run frames; the range is hue 44 to 62, saturation 95 or more, value
   110 to 205. Lit grass is as green but paler and brighter (saturation 60 to
   115, value 220 to 250): under a darker capture its brightest pixels come
   into the range, as stray green around the hook. Its outline is white, saturation 60 or less and value 195 or
   more at any hue. *)
let mark_colour =
  Switch.Find_probe.filter { min = 0xff2c5f6e; max = 0xff3effcd }

let white = Switch.Find_probe.filter { min = 0xff0000c3; max = 0xffb33cff }

(* The smallest hook seen is about 150 pixels; the dot under it, its own blob,
   is under 120 and is not asked for. *)
let min_area = 120.

(* The outline is 4 to 6 pixels wide. *)
let ring_px = 6.

(* The mark's green near a hook, over the hook's own: the dot, 0.1 or less.
   Leaves and lit grass in the mark's green have more of it all around. *)
let stray_px = 24.

(* Over 99 hooks in 13 runs' 960x540 frames a hook is
   20 to 94 pixels wide and 26 to 116 tall, 0.9 to 3.6 times as tall as wide;
   it fills 0.31 to 0.42 of its box, its ring is 0.3 white or more and its
   stray 0.47 or less. What comes nearest without being one: a white flower's
   stem on lit grass (18 wide, ring 0.34, stray 0.32), a leaf at a tree's top
   (cut by the frame's top), a shoe's sole (fill 0.46, stray 0.9 and more). *)
type hook = {
  min_aspect : float;
  max_aspect : float;
  min_width : float;
  min_height : float;
  max_width : float;  (** the largest seen is 94 by 116, near the player *)
  max_height : float;
  min_solid : float;
  max_solid : float;
  min_ring : float;
  max_stray : float;
}

let hook =
  {
    min_aspect = 0.9;
    max_aspect = 3.6;
    min_width = 20.;
    min_height = 24.;
    max_width = 160.;
    max_height = 200.;
    min_solid = 0.3;
    max_solid = 0.45;
    min_ring = 0.3;
    max_stray = 0.5;
  }

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id whole_frame
    (Wire.Blob_find.params ~hsv:true ~margin:stray_px
       ~min_size:(hook.min_width, hook.min_height)
       ~max_size:(hook.max_width, hook.max_height)
       ~ground:([ white ], ring_px) ~filters:[ mark_colour ] ~min_area ())

let half = 0.5

(* The frame's width in the probe's pixels. A shape the frame's side cuts is
   not judged. *)
let frame_width = 1920.

(* A shape that starts this low is a subtitle's, a flower's or the player's
   shoe: a mark stands over a Pokémon's head, and the lowest seen starts at
   row 708 (a Pokémon beside the player). *)
let bottom_rows = 780.

(* Wholly in the frame and above the subtitle rows. *)
let placed (b : Wire.Blob_find.blob) =
  b.x > 0. && b.y > 0. && b.x +. b.w < frame_width && b.y < bottom_rows

let shaped (b : Wire.Blob_find.blob) =
  b.w >= hook.min_width && b.h >= hook.min_height
  && b.h /. b.w >= hook.min_aspect
  && b.h /. b.w <= hook.max_aspect
  && b.fill >= hook.min_solid && b.fill <= hook.max_solid

let ringed (b : Wire.Blob_find.blob) =
  Option.fold ~none:false ~some:(fun r -> r >= hook.min_ring) b.ground
  && Option.fold ~none:false ~some:(fun s -> s <= hook.max_stray) b.stray

let is_hook b = placed b && shaped b && ringed b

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
  |> List.filter is_hook |> List.map mark_of
  |> List.sort (fun a b -> compare b.h a.h)
