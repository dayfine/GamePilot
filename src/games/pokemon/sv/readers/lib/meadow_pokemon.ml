type sighting = { x : float; y : float; w : float; h : float; grass : float }

let probe_id = "sv.meadow_pokemon"

let whole_frame =
  Switch.Native_box.of_fractions
    { left = 0.; top = 0.; width = 1.; height = 1. }

(* The probe reads its ranges as OpenCV's 8-bit HSV, so each range is written
   0xffHHSSVV: hue 0..179 (degrees over 2), saturation and value 0..255. The
   herd is hue 4 to 31, saturation 116 and value 91 or more; grass hue 34 to 92,
   saturation 55 and value 30 or more, sunlit or in a tree's shade. *)
let herd = Switch.Find_probe.filter { min = 0xff04745b; max = 0xff1fffff }
let grass = Switch.Find_probe.filter { min = 0xff22371e; max = 0xff5cffff }
let min_area = 100.
let ring_px = 12.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id whole_frame
    (Wire.Blob_find.params ~hsv:true ~ground:([ grass ], ring_px)
       ~filters:[ herd ] ~min_area ())

let min_grass = 0.4

(* A subtitle's name bar is this colour too, and much wider than tall. *)
let max_aspect = 5.

(* The player stands at screen centre, with the pack's orange strap. *)
let player_left = 760.
let player_right = 1200.
let player_top = 320.
let player_bottom = 900.

(* The minimap's corner: its orange quest marker. *)
let minimap_left = 1500.
let minimap_top = 750.

(* Below this row is what stands beside or behind the player: companions cut
   by the frame's edge. *)
let beside_top = 930.
let half = 0.5

let overlaps_player (b : Wire.Blob_find.blob) =
  b.x +. b.w > player_left
  && b.x < player_right
  && b.y +. b.h > player_top
  && b.y < player_bottom

let in_minimap (b : Wire.Blob_find.blob) =
  b.x +. b.w > minimap_left && b.y +. b.h > minimap_top

let is_pokemon (b : Wire.Blob_find.blob) =
  b.h > 0.
  && b.w /. b.h < max_aspect
  && Option.fold ~none:false ~some:(fun g -> g >= min_grass) b.ground
  && b.y +. b.h < beside_top
  && (not (overlaps_player b))
  && not (in_minimap b)

let sighting_of (b : Wire.Blob_find.blob) =
  {
    x = b.x;
    y = b.y;
    w = b.w;
    h = b.h;
    grass = Option.value ~default:0. b.ground;
  }

let feet s = (s.x +. (s.w *. half), s.y +. s.h)

let sightings m =
  Switch.Find_probe.read m probe_id
  |> List.filter is_pokemon |> List.map sighting_of
  |> List.sort (fun a b -> compare (b.y +. b.h) (a.y +. a.h))
