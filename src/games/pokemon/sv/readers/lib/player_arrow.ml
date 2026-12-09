(* The filter takes the arrow's orange-yellow (about (255, 207, 0)) and the
   dot's inner yellow, not the view cone's paler yellow (green 240 and up, or
   blue 40 and up) nor the icons' orange (green under 160). On 370 captures
   the dot's middle lies within 0.2 px of the centre and the arrow's 22.5 to
   24.5 px out; the middle of the arrow's box lies within 7 degrees of its
   centre of gravity. On a north-locked minimap the arrow's angle is the
   compass heading itself, and [heading_deg] with that N (0) still holds. *)

let id = "sv.player_arrow"
let box : Switch.Native_box.t = { x = 1702; y = 862; w = 76; h = 76 }

let yellow : Wire.Blob_find.filter =
  let red_lo = 225 and red_hi = 255 and green_lo = 170 and green_hi = 235 in
  let blue_hi = 35 in
  { low = (red_lo, green_lo, 0); high = (red_hi, green_hi, blue_hi) }

(* The arrow's least pixels: every blob below this is noise. *)
let min_area = 25.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id box
    (Wire.Blob_find.params ~filters:[ yellow ] ~min_area ())

type point = { px : float; py : float }

(* The minimap's centre, pixels of the 1080p frame: the dot's centre of
   gravity on every capture (370 of them, within 0.2 px). *)
let centre = { px = 1739.2; py = 899.4 }

type span = { lo : float; hi : float }

type bounds = {
  dot_side : span;
  dot_off_centre : float;
  arrow_area : span;
  arrow_side : span;
  arrow_ring : span;
}

let bounds =
  {
    dot_side = { lo = 14.; hi = 32. };
    dot_off_centre = 4.;
    arrow_area = { lo = 25.; hi = 160. };
    arrow_side = { lo = 5.; hi = 17. };
    arrow_ring = { lo = 19.; hi = 27. };
  }

let within s v = v >= s.lo && v <= s.hi
let full_turn = 2. *. Float.pi

(* The blob's middle, right of and above the centre. *)
let offset (b : Wire.Blob_find.blob) =
  (b.x +. (b.w /. 2.) -. centre.px, centre.py -. (b.y +. (b.h /. 2.)))

let is_dot (b : Wire.Blob_find.blob) =
  let dx, dy = offset b in
  within bounds.dot_side b.w && within bounds.dot_side b.h
  && Float.hypot dx dy <= bounds.dot_off_centre

(* A blob's pixels: its fill of its box. *)
let area (b : Wire.Blob_find.blob) = b.fill *. b.w *. b.h

let arrow_angle (b : Wire.Blob_find.blob) =
  let dx, dy = offset b in
  let on_ring = within bounds.arrow_ring (Float.hypot dx dy) in
  if
    on_ring
    && within bounds.arrow_area (area b)
    && within bounds.arrow_side b.w
    && within bounds.arrow_side b.h
  then
    let a = Float.atan2 dx dy in
    Some (if a < 0. then a +. full_turn else a)
  else None

let arrow_angle_of_blobs blobs =
  if not (List.exists is_dot blobs) then None
  else
    match List.filter_map arrow_angle blobs with [ a ] -> Some a | _ -> None

let read m =
  match Switch.Find_probe.read m id with
  | [] -> None
  | blobs -> arrow_angle_of_blobs blobs

let degrees_per_turn = 360.
let half_turn_deg = 180.

let wrap_deg d =
  let d = Float.rem d degrees_per_turn in
  let d = if d < 0. then d +. degrees_per_turn else d in
  if d >= degrees_per_turn then 0. else d

let signed_deg d =
  let d = wrap_deg d in
  if d > half_turn_deg then d -. degrees_per_turn else d

let deg_of_rad r = r /. full_turn *. degrees_per_turn

(* The camera faces as far anticlockwise of north as the N sits clockwise of
   the minimap's top (Camera_turn's heading_of_north_angle); the player faces
   the arrow's angle clockwise of the camera. *)
let heading_deg ~north ~arrow = wrap_deg (deg_of_rad (arrow -. north))

type facing_gap = { off_camera_deg : float; off_target_deg : float }

let facing_gap ~north ~arrow ~target_deg =
  {
    off_camera_deg = signed_deg (deg_of_rad arrow);
    off_target_deg = signed_deg (heading_deg ~north ~arrow -. target_deg);
  }
