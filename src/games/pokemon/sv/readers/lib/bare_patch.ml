let id = "sv.bare_patch"

(* 0xffHHSSVV: hue, saturation, value. The hue is wide because brown this pale
   changes hue with the slightest tint. *)
let bare_ground =
  Switch.Find_probe.filter { min = 0xff050c87; max = 0xff3c37d7 }

let least_area = 1200.

(* Smaller than the patch is high from afar, larger than far flowers and
   stones. *)
let least_side = 6.

(* Ground seen along the lawn lies flat; an earth bank, a tree's trunk and hair,
   which can have its colour, stand. *)
let least_width_by_height = 2.7

let down_to_the_knees : Switch.Native_box.t =
  { x = 0; y = 0; w = Switch.Native_box.frame_width; h = 756 }

let probes ~picture =
  Switch.Find_probe.probe ~picture ~id down_to_the_knees
    (Wire.Blob_find.params ~hsv:true ~filters:[ bare_ground ]
       ~open_size:(least_side, least_side) ~min_area:least_area ())

let lies_flat (b : Wire.Blob_find.blob) = b.w >= least_width_by_height *. b.h

let larger a (b : Wire.Blob_find.blob) =
  match a with
  | Some a when Standout_shapes.(pixels a >= pixels b) -> Some a
  | _ -> Some b

let read m =
  Switch.Find_probe.read m id
  |> List.filter lies_flat |> List.fold_left larger None
  |> Option.map Switch.Find_probe.box_of
