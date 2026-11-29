(* Test fixtures: a probes file's images and their probes, read with
   [Wire.read_image_probes]. A file that does not decode fails the test, with
   the path and the decoder's message. *)

let read_image_probes path =
  match Wire.read_image_probes path with
  | Ok images -> images
  | Error e -> failwith (path ^ ": " ^ e)
