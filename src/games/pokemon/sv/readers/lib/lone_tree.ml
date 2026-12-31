let patches_id = "sv.lone_tree.patches"
let solid_id = "sv.lone_tree.solid"

(* 0xffHHSSVV: hue, saturation, value. *)
let leaves = Switch.Find_probe.filter { min = 0xff263c2d; max = 0xff5cffff }
let least_area = 4500.

(* Gaps between leaves are closer together than this. Far grass has none, and
   nor has a far crown in haze. *)
let solid_side = 24.
let most_solid = 0.8

(* A crown hangs above the player's waist; the lawn reaches lower. *)
let lowest_foot = 750.

(* A crown, even one cut off by the top of the picture, is less flat than this;
   a strip of lawn beyond a river or a rise is flatter. *)
let most_width_for_height = 5.

(* The trunk and the branches cut a crown into pieces this close together. *)
let widest_cut = 100.

let whole : Switch.Native_box.t =
  {
    x = 0;
    y = 0;
    w = Switch.Native_box.frame_width;
    h = Switch.Native_box.frame_height;
  }

let probes ~picture =
  let find id params = Switch.Find_probe.probe ~picture ~id whole params in
  let filters = [ leaves ] in
  find patches_id
    (Wire.Blob_find.params ~hsv:true ~filters ~min_area:least_area ())
  @ find solid_id
      (Wire.Blob_find.params ~hsv:true ~filters
         ~open_size:(solid_side, solid_side)
         ~min_area:(solid_side *. solid_side) ())

let inside (patch : Wire.Blob_find.blob) (b : Wire.Blob_find.blob) =
  b.x >= patch.x && b.y >= patch.y
  && b.x +. b.w <= patch.x +. patch.w
  && b.y +. b.h <= patch.y +. patch.h

let is_smooth solid patch =
  let parts = List.filter (inside patch) solid in
  List.fold_left (fun sum b -> sum +. Standout_shapes.pixels b) 0. parts
  > most_solid *. Standout_shapes.pixels patch

let is_strip (b : Wire.Blob_find.blob) = b.w > most_width_for_height *. b.h

let joined (a : Wire.Blob_find.blob) (b : Wire.Blob_find.blob) =
  let x = Float.min a.x b.x and y = Float.min a.y b.y in
  let right = Float.max (a.x +. a.w) (b.x +. b.w) in
  let foot = Float.max (a.y +. a.h) (b.y +. b.h) in
  { a with x; y; w = right -. x; h = foot -. y }

(* This piece of a crown with every other that hangs together with it, however
   much higher or lower. *)
let rec whole_crown (piece : Wire.Blob_find.blob) others =
  let is_near (b : Wire.Blob_find.blob) =
    b.x -. (piece.x +. piece.w) <= widest_cut
    && piece.x -. (b.x +. b.w) <= widest_cut
  in
  match List.partition is_near others with
  | [], _ -> piece
  | near, rest -> whole_crown (List.fold_left joined piece near) rest

let read m =
  let solid = Switch.Find_probe.read m solid_id in
  let is_crown (b : Wire.Blob_find.blob) =
    b.y +. b.h <= lowest_foot && (not (is_strip b)) && not (is_smooth solid b)
  in
  let largest_first =
    Switch.Find_probe.read m patches_id
    |> List.filter is_crown
    |> List.sort (fun a b ->
           Standout_shapes.(Float.compare (pixels b) (pixels a)))
  in
  match largest_first with
  | [] -> None
  | largest :: others ->
      Some (Switch.Find_probe.box_of (whole_crown largest others))
