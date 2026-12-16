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

(* The player stands at screen centre, with the pack's orange strap: at the
   walking camera the player's box is about 900 to 1044 across and 600 to 924
   down. A wider box hides the ground straight ahead: of 32 herd Pokémon within
   3 s of running that a box of 760 to 1200 by 320 to 900 lost, 22 stood in it
   and one touched the player. *)
type columns = { left : float; right : float }

let player = { left = 840.; right = 1100. }
let player_top = 540.
let player_bottom = 900.

(* The player's red gloves swing out to either side when turning; they are 14
   pixels tall, and a Pokémon this near is 30 and more. *)
let hands = { left = 760.; right = 1200. }
let hand_height = 24.

(* The minimap is a circle 1601 to 1881 across and 763 to 1043 down; its brown
   ground and orange quest marker read as one blob of about 130 by 145 inside
   it. A blob that starts inside this corner is the minimap's; a Pokémon that
   only reaches into the corner is still a Pokémon. *)
let minimap_left = 1560.
let minimap_top = 720.

(* A subtitle's name bar ends in two gold dots, 14 pixels at most, on these
   rows; a Pokémon that low on the screen is far larger. *)
type name_bar = { top : float; bottom : float; dot : float }

let name_bar = { top = 800.; bottom = 860.; dot = 16. }

(* Below this row is what stands beside or behind the player: companions cut
   by the frame's edge. *)
let beside_top = 930.
let half = 0.5

let overlaps columns (b : Wire.Blob_find.blob) =
  b.x +. b.w > columns.left
  && b.x < columns.right
  && b.y +. b.h > player_top
  && b.y < player_bottom

let overlaps_player (b : Wire.Blob_find.blob) =
  overlaps player b || (b.h < hand_height && overlaps hands b)

let in_minimap (b : Wire.Blob_find.blob) =
  b.x >= minimap_left && b.y >= minimap_top

let is_name_bar_dot (b : Wire.Blob_find.blob) =
  b.y >= name_bar.top && b.y <= name_bar.bottom && b.w <= name_bar.dot
  && b.h <= name_bar.dot

let on_ground (b : Wire.Blob_find.blob) =
  b.y +. b.h < beside_top
  && (not (overlaps_player b))
  && (not (in_minimap b))
  && not (is_name_bar_dot b)

let is_pokemon (b : Wire.Blob_find.blob) =
  b.h > 0.
  && b.w /. b.h < max_aspect
  && Option.fold ~none:false ~some:(fun g -> g >= min_grass) b.ground
  && on_ground b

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
