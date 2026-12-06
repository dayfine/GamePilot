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
