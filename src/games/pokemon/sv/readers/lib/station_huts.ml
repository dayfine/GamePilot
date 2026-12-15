let template = "area-zero-station-huts.png"
let id = "sv.station_huts.stripes"

(* The huts stand in the far scene: the top of the frame, above the player and
   clear of the minimap. *)
let band : Switch.Native_box.t = { x = 0; y = 0; w = 1920; h = 450 }

(* OpenCV's 8-bit HSV, 0xffHHSSVV: the lit blue stripes of the huts' walls, hue
   103 to 114 with saturation 100 and value 160 or more. A boulder's shaded
   face has the hue but is darker (value under 135 on three frames). *)
let stripes =
  [ Switch.Find_probe.filter { min = 0xff6764a0; max = 0xff72ffff } ]

(* A stripe's piece is small. *)
let min_area = 40.

(* Fewer stripe pixels than this in the band are not the huts: they showed
   2600 to 6400 on three frames, a boulder's lit specks under 250. *)
let min_pixels = 1200.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id band
    (Wire.Blob_find.params ~hsv:true ~filters:stripes ~min_area ())

let pixels (b : Wire.Blob_find.blob) = b.fill *. b.w *. b.h

let centre_x m =
  let blobs = Switch.Find_probe.read m id in
  let total = List.fold_left (fun a b -> a +. pixels b) 0. blobs in
  if total < min_pixels then None
  else
    let moment =
      List.fold_left
        (fun a (b : Wire.Blob_find.blob) ->
          a +. ((b.x +. (b.w /. 2.)) *. pixels b))
        0. blobs
    in
    Some (int_of_float (moment /. total))
