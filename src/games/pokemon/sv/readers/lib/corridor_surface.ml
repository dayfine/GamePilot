type surface = Grass | Rock_trail | Cave_stone
type reading = { left : float; centre : float; right : float }

let surface_of_string = function
  | "grass" -> Some Grass
  | "rock_trail" -> Some Rock_trail
  | "cave_stone" -> Some Cave_stone
  | _ -> None

let surface_to_string = function
  | Grass -> "grass"
  | Rock_trail -> "rock_trail"
  | Cave_stone -> "cave_stone"

(* Three lower-half walking-camera sectors (1920x1080 native coordinates):
   y = 55%..90% (594..972), x = 8%..36%, 36%..64%, 64%..92%. *)
let sector_y = 594
let sector_h = 378
let sector_w = 538
let sector_area = float_of_int (sector_w * sector_h)
let left_x = 154
let centre_x = 691
let right_x = 1229

let sector_box x : Switch.Native_box.t =
  { x; y = sector_y; w = sector_w; h = sector_h }

(* Calibrated OpenCV 8-bit HSV (0xffHHSSVV) from Area Zero walkthrough and
   Console A recordings:
   - Grass: sunlit H 48..72 S 35..145 V 100..255 + shaded H 73..95 S 70..225 V 45..135
   - Rock_trail: neutral grey S 0..40 V 95..215
   - Cave_stone: bright cyan-blue floor H 98..114 S 100..255 V 105..185
     (excludes darker blue cave walls and boulders V 65..95) *)
let filters_of = function
  | Grass ->
      List.map Switch.Find_probe.filter
        [
          { min = 0xff302364; max = 0xff4891ff };
          { min = 0xff49462d; max = 0xff5fe187 };
        ]
  | Rock_trail ->
      [ Switch.Find_probe.filter { min = 0xff00005f; max = 0xffb328d7 } ]
  | Cave_stone ->
      [ Switch.Find_probe.filter { min = 0xff626469; max = 0xff72ffb9 } ]

let min_area = 250.

let probe_id surface side =
  Printf.sprintf "sv.corridor_surface.%s.%s" (surface_to_string surface) side

let sectors =
  [ ("left", left_x); ("centre", centre_x); ("right", right_x) ]

let probes ~picture surface =
  let params =
    Wire.Blob_find.params ~hsv:true ~filters:(filters_of surface) ~min_area ()
  in
  List.concat_map
    (fun (side, x) ->
      Switch.Find_probe.probe ~picture ~id:(probe_id surface side)
        (sector_box x) params)
    sectors

let share m surface side =
  let pixels =
    List.fold_left
      (fun acc (b : Wire.Blob_find.blob) -> acc +. (b.fill *. b.w *. b.h))
      0.
      (Switch.Find_probe.read m (probe_id surface side))
  in
  Float.min 1. (pixels /. sector_area)

let read surface m =
  {
    left = share m surface "left";
    centre = share m surface "centre";
    right = share m surface "right";
  }

let default_ahead_share = 0.25
let ahead_present ?(min_share = default_ahead_share) r = r.centre >= min_share
