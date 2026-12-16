type sighting = { x : float; y : float; w : float; h : float; grass : float }

let probe_id = "sv.meadow_pokemon"

let whole_frame =
  Switch.Native_box.of_fractions
    { left = 0.; top = 0.; width = 1.; height = 1. }

(* The probe reads its ranges as OpenCV's 8-bit HSV, so each range is written
   0xffHHSSVV: hue 0..179 (degrees over 2), saturation and value 0..255. The
   herd is hue 16 to 28, saturation 116 and value 91 or more: a Girafarig's
   yellow is hue 19 to 25, and the floor sits midway between it and the
   uniform's, for another capture card's colours. Scarlet's uniform orange (the player's pack strap and
   gloves, the friends who walk along) is hue 4 to 10, and a subtitle's gold
   name bar 30 and 31: both stay outside, so no part of the screen needs
   hiding for them. Grass is hue 34 to 92, saturation 55 and value 30 or more,
   sunlit or in a tree's shade. *)
let herd = Switch.Find_probe.filter { min = 0xff10745b; max = 0xff1cffff }
let grass = Switch.Find_probe.filter { min = 0xff22371e; max = 0xff5cffff }
let min_area = 100.
let ring_px = 12.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id whole_frame
    (Wire.Blob_find.params ~hsv:true ~ground:([ grass ], ring_px)
       ~filters:[ herd ] ~min_area ())

(* A Pokémon beside the player has the player, not grass, on one side of its
   box. *)
let min_grass = 0.3

(* A subtitle's name bar is this colour too, and much wider than tall. *)
let max_aspect = 5.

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

let in_minimap (b : Wire.Blob_find.blob) =
  b.x >= minimap_left && b.y >= minimap_top

let is_name_bar_dot (b : Wire.Blob_find.blob) =
  b.y >= name_bar.top && b.y <= name_bar.bottom && b.w <= name_bar.dot
  && b.h <= name_bar.dot

(* A dialog's box starts with a gold mark, 42 by 44 at (482, 780); its dark
   panel reads as shaded grass on some capture cards. *)
type mark = {
  left : float;
  right : float;
  top : float;
  bottom : float;
  side : float;
}

let dialog_mark =
  { left = 470.; right = 500.; top = 770.; bottom = 790.; side = 50. }

let is_dialog_mark (b : Wire.Blob_find.blob) =
  b.x >= dialog_mark.left && b.x <= dialog_mark.right && b.y >= dialog_mark.top
  && b.y <= dialog_mark.bottom && b.w <= dialog_mark.side
  && b.h <= dialog_mark.side

(* A blob that starts in the bottom rows is a dialog's arrow or a prompt; a
   Pokémon beside the player reaches down into them from above. *)
let bottom_rows = 930.

let on_ground (b : Wire.Blob_find.blob) =
  b.y < bottom_rows
  && (not (in_minimap b))
  && (not (is_name_bar_dot b))
  && not (is_dialog_mark b)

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

let half = 0.5
let feet s = (s.x +. (s.w *. half), s.y +. s.h)

let sightings m =
  Switch.Find_probe.read m probe_id
  |> List.filter is_pokemon |> List.map sighting_of
  |> List.sort (fun a b -> compare (b.y +. b.h) (a.y +. a.h))
