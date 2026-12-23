type sighting = { x : float; y : float; w : float; h : float; grass : float }

let probe_id = "sv.overworld_pokemon"

let whole_frame =
  Switch.Native_box.of_fractions
    { left = 0.; top = 0.; width = 1.; height = 1. }

(* OpenCV 8-bit HSV, 0xffHHSSVV (hue in half degrees). Herd: hue 16-28, V >= 150
   (0x96); a Girafarig's yellow is hue 19-25 with V 187-245, while Violet's
   brown hair is darker (V 91-143) and would otherwise trigger self-dodges when
   turning sideways outside [player_head]. Scarlet's uniform orange is 4-10 and
   a subtitle's gold name bar is 30-31, both outside. Grass: hue 34-92, sunlit
   or in shade. *)
let herd = Switch.Find_probe.filter { min = 0xff107496; max = 0xff1cffff }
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

let half = 0.5

type box_bounds = { left : float; right : float; top : float; bottom : float }

let player_head = { left = 820.; right = 1100.; top = 540.; bottom = 625. }
let player_body = { left = 880.; right = 1010.; top = 530.; bottom = 960. }

let centre_in bounds (b : Wire.Blob_find.blob) =
  let cx = b.x +. (b.w *. half) and cy = b.y +. (b.h *. half) in
  cx >= bounds.left && cx <= bounds.right && cy >= bounds.top
  && cy <= bounds.bottom

let on_player_head b = centre_in player_head b
let on_player b = centre_in player_body b

let is_pokemon (b : Wire.Blob_find.blob) =
  b.h > 0.
  && b.w /. b.h < max_aspect
  && (not (on_player b))
  && (not (on_player_head b))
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

let cave_probe_id = "sv.cave_pokemon"
let warm = Switch.Find_probe.filter { min = 0xff0b325f; max = 0xff20ffff }
let pink_hi = Switch.Find_probe.filter { min = 0xffa41c8c; max = 0xffb355dc }
let pink_lo = Switch.Find_probe.filter { min = 0xff001c8c; max = 0xff0655dc }
let venomoth = Switch.Find_probe.filter { min = 0xff722a73; max = 0xff94beff }
let cave_stone = Switch.Find_probe.filter { min = 0xff5e5037; max = 0xff6effb4 }
let cave_min_side = 14.
let cave_min_area = 300.

let is_cave_pokemon (b : Wire.Blob_find.blob) =
  b.h > 0.
  && b.w /. b.h < max_aspect
  && b.fill *. b.w *. b.h >= cave_min_area
  && (not (on_player b))
  && (not (on_player_head b))
  && Option.fold ~none:false ~some:(fun g -> g >= min_grass) b.ground
  && on_ground b

let cave_probes ~picture =
  Switch.Find_probe.probe ~picture ~id:cave_probe_id whole_frame
    (Wire.Blob_find.params ~hsv:true
       ~min_size:(cave_min_side, cave_min_side)
       ~ground:([ cave_stone ], ring_px)
       ~filters:[ warm; pink_hi; pink_lo; venomoth ]
       ~min_area ())

let cave_sightings m =
  Switch.Find_probe.read m cave_probe_id
  |> List.filter is_cave_pokemon
  |> List.map sighting_of
  |> List.sort (fun a b -> compare (b.y +. b.h) (a.y +. a.h))
