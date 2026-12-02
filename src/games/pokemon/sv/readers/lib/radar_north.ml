let template = "src/games/pokemon/sv/assets/templates/direction_north.png"
let id = "sv.radar_north"

let radar =
  Switch.Native_box.of_fractions
    { left = 0.815; top = 0.680; width = 0.180; height = 0.310 }

let green : Wire.Blob_find.filter =
  let green_lo = 100 and red_hi = 50 and green_hi = 230 and blue_hi = 80 in
  { low = (0, green_lo, 0); high = (red_hi, green_hi, blue_hi) }

let min_area = 50.
let max_score = 60.

(* write_find_templates.py's crop of DirectionIcon-Template.png with the
   matcher's range (0, 100, 30) to (50, 230, 85), and the fork's matcher
   bounds. *)
let north : Switch.Blob_template.t =
  {
    width = 16;
    height = 16;
    fill = 0.695312;
    aspect_lower = 0.8;
    aspect_upper = 1.2;
    fill_lower = 0.8;
    fill_upper = 1.2;
  }

let probes ~picture ~template =
  Switch.Find_probe.probe ~template ~picture ~id radar
    (Wire.Blob_find.params ~filters:[ green ] ~min_area ())

(* The radar's centre, game pixels of the 1080p frame. *)
type point = { px : float; py : float }
(* A point, as fractions of the frame or in its pixels as named. *)

(* The fork's fallback centre, fractions of the frame. *)
let centre_fraction = { px = 0.9061; py = 0.8328 }

let centre =
  let frame_w = float_of_int Switch.Native_box.frame_width
  and frame_h = float_of_int Switch.Native_box.frame_height in
  { px = centre_fraction.px *. frame_w; py = centre_fraction.py *. frame_h }

type ring = { inner : float; outer : float }

let ring = { inner = 135.; outer = 155. }
let full_turn = 2. *. Float.pi

let north_angle_at (b : Wire.Blob_find.blob) =
  let dx = b.x +. (b.w /. 2.) -. centre.px
  and dy = centre.py -. (b.y +. (b.h /. 2.)) in
  let r = Float.hypot dx dy in
  if r < ring.inner || r > ring.outer then None
  else
    let a = Float.atan2 dx dy in
    Some (if a < 0. then a +. full_turn else a)

let split_y_tol = 2.
let split_h_tol = 3.
let split_gap_tol = 2.
let split_side_lo = 13.
let split_side_hi = 20.
let in_side_range v = v >= split_side_lo && v <= split_side_hi

let union_box (left : Wire.Blob_find.blob) (right : Wire.Blob_find.blob) =
  let x = Float.min left.x right.x in
  let y = Float.min left.y right.y in
  let w = Float.max (left.x +. left.w) (right.x +. right.w) -. x in
  let h = Float.max (left.y +. left.h) (right.y +. right.h) -. y in
  if in_side_range w && in_side_range h then Some { left with x; y; w; h }
  else None

let merged_split_box (a : Wire.Blob_find.blob) (b : Wire.Blob_find.blob) =
  let left, right = if a.x <= b.x then (a, b) else (b, a) in
  let aligned =
    Float.abs (left.y -. right.y) <= split_y_tol
    && Float.abs (left.h -. right.h) <= split_h_tol
    && right.x <= left.x +. left.w +. split_gap_tol
  in
  if aligned then union_box left right else None

let pair_angle a b = Option.bind (merged_split_box a b) north_angle_at

let rec split_north_angle = function
  | [] | [ _ ] -> None
  | a :: rest -> (
      match List.find_map (pair_angle a) rest with
      | Some _ as hit -> hit
      | None -> split_north_angle rest)

let north_angle_of_blobs blobs =
  match
    List.find_map
      (fun b ->
        if Switch.Blob_template.matches north ~max_score b then north_angle_at b
        else None)
      blobs
  with
  | Some _ as hit -> hit
  | None -> split_north_angle blobs

let read m =
  match Switch.Find_probe.read m id with
  | [] -> None
  | blobs -> north_angle_of_blobs blobs
