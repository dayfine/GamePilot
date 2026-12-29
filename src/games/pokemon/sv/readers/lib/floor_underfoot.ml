type floor = Grass | Cave_stone

(* Grass in sun or shade. The cave's green light is darker, or bluer. *)
let grass = Switch.Find_probe.filter { min = 0xff22373c; max = 0xff55ffff }

(* The feet stand in the first, wherever the camera's tilt has them; the second
   is all above it. *)
let feet : Switch.Native_box.t = { x = 480; y = 670; w = 960; h = 334 }

let view : Switch.Native_box.t =
  { x = 0; y = 0; w = Switch.Native_box.frame_width; h = 670 }

let feet_id = "sv.floor_underfoot.feet"
let view_id = "sv.floor_underfoot.view"

(* A smaller patch of a colour is noise. *)
let least_area = 27.

let probe ~picture id box filters =
  Switch.Find_probe.probe ~picture ~id box
    (Wire.Blob_find.params ~hsv:true ~filters ~min_area:least_area ())

let probes ~picture =
  probe ~picture feet_id feet [ grass; Standout_cave.stone ]
  @ probe ~picture view_id view [ grass ]

let share m id (box : Switch.Native_box.t) filter =
  match Effects.probe m id with
  | Some (Wire.Find { blobs }) ->
      let found =
        List.filter (fun b -> b.Wire.Blob_find.filter = filter) blobs
      in
      Some (Standout_shapes.pixels_of_all found /. float_of_int (box.w * box.h))
  | _ -> None

let grass_in_view m = share m view_id view 0

let lead m =
  match (share m feet_id feet 0, share m feet_id feet 1) with
  | Some grass, Some stone -> Some (grass -. stone)
  | _ -> None

let least_lead = 0.4
let most_grass_in_cave = 0.03

let read m =
  match (lead m, grass_in_view m) with
  | Some lead, Some _ when lead >= least_lead -> Some Grass
  | Some lead, Some view when lead <= -.least_lead && view < most_grass_in_cave
    ->
      Some Cave_stone
  | _ -> None
