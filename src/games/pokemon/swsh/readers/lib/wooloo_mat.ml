let probe_id = "swsh.wooloo_mat"

(* The top strip shows the far end beyond the mat, as for the wool. *)
let top_strip = 54

let search_box : Switch.Native_box.t =
  {
    x = 0;
    y = top_strip;
    w = Switch.Native_box.frame_width;
    h = Switch.Native_box.frame_height - top_strip;
  }

(* The mat reads 75/107/190 at its median. *)
let blue = [ Switch.Find_probe.filter { min = 0xff003c8c; max = 0xff82a0ff } ]

(* A far mat is about 9000 pixels; a mat picture's blue inside is 2000. *)
let min_area = 2000.

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id:probe_id search_box
    (Wire.Blob_find.params ~filters:blue ~min_area ())

let read m = Switch.Find_probe.read m probe_id

let beyond mats (b : Wooloo_flock.blob) =
  List.exists (fun (mat : Wire.Blob_find.blob) -> b.y <= mat.y +. mat.h) mats

let inside (outer : Wire.Blob_find.blob) (b : Wire.Blob_find.blob) =
  outer != b && b.x >= outer.x && b.y >= outer.y
  && b.x +. b.w <= outer.x +. outer.w
  && b.y +. b.h <= outer.y +. outer.h

(* The blue inside a mat's white pictures reads as mats of its own: a blob
   inside another goes with it. *)
let outer mats =
  List.filter (fun b -> not (List.exists (fun o -> inside o b) mats)) mats

let north_of ~player_y mats =
  List.filter
    (fun (mat : Wire.Blob_find.blob) -> mat.y +. mat.h < player_y)
    (outer mats)

let south_of ~player_y mats =
  List.filter (fun (mat : Wire.Blob_find.blob) -> mat.y > player_y) (outer mats)

(* A mat whose top edge is this far down the frame has the bales beyond it
   clear of the top strip. *)
let near_top = 250.

let beside_or_ahead ~player_y mats =
  List.exists
    (fun (mat : Wire.Blob_find.blob) -> mat.y >= near_top && mat.y < player_y)
    (outer mats)
