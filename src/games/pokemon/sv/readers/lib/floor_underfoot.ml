type floor = Grass | Cave_stone

(* Grass in sun or shade. The cave's green light is darker, or bluer. *)
let grass = Switch.Find_probe.filter { min = 0xff22373c; max = 0xff55ffff }

(* A river's bed, and a pale rock in the sun. *)
let pale_grey = Switch.Find_probe.filter { min = 0xff00005f; max = 0xffb45fd7 }

(* The ground round the feet, at the camera's usual tilts; the second is all
   above it. *)
let feet : Switch.Native_box.t = { x = 480; y = 670; w = 960; h = 334 }

let view : Switch.Native_box.t =
  { x = 0; y = 0; w = Switch.Native_box.frame_width; h = 670 }

(* The top of the picture, where the cave's roof and walls are near black. *)
let overhead : Switch.Native_box.t =
  { x = 0; y = 0; w = Switch.Native_box.frame_width; h = 180 }

let near_black = Switch.Find_probe.filter { min = 0xff000000; max = 0xffffff37 }
let feet_id = "sv.floor_underfoot.feet"
let view_id = "sv.floor_underfoot.view"
let overhead_id = "sv.floor_underfoot.overhead"

let probe ~picture id box filters =
  Switch.Find_probe.probe ~picture ~id box
    (Wire.Blob_find.params ~hsv:true ~filters ~min_area:Grass_ahead.least_area
       ())

(* A blob's [filter] counts along these. *)
let round_the_feet =
  [ grass; Standout_cave.stone; pale_grey; Beyond_grass.rock_blue ]

let probes ~picture =
  probe ~picture feet_id feet round_the_feet
  @ probe ~picture view_id view [ grass ]
  @ probe ~picture overhead_id overhead [ near_black ]

let share m id (box : Switch.Native_box.t) filter =
  match Effects.probe m id with
  | Some (Wire.Find { blobs }) ->
      let found =
        List.filter (fun b -> b.Wire.Blob_find.filter = filter) blobs
      in
      Some (Standout_shapes.pixels_of_all found /. float_of_int (box.w * box.h))
  | _ -> None

let grass_in_view m = share m view_id view 0
let dark_overhead m = share m overhead_id overhead 0

let lead m =
  match (share m feet_id feet 0, share m feet_id feet 1) with
  | Some grass, Some stone -> Some (grass -. stone)
  | _ -> None

let least_on_grass = 0.5
let most_off_grass = 0.15

(* Pale stone fills a boulder's face too, but with dark cracks and shaded sides.
   A river's bed and gravel, where pale, have next to none. *)
let least_pale_face = 0.3
let least_cracks = 0.06

let pale_and_dark m =
  match (share m feet_id feet 2, share m feet_id feet 3) with
  | Some pale, Some dark -> Some (pale, dark)
  | _ -> None

let faces_a_rock m =
  match pale_and_dark m with
  | Some (pale, dark) -> pale >= least_pale_face && dark >= least_cracks
  | None -> false

let on_grass m =
  Option.bind (share m feet_id feet 0) (fun grass ->
      if grass >= least_on_grass then Some true
      else if grass <= most_off_grass && not (faces_a_rock m) then Some false
      else None)

let least_lead = 0.4
let most_grass_in_cave = 0.03
let least_dark_overhead = 0.45

let in_cave m =
  match (grass_in_view m, dark_overhead m) with
  | Some grass, Some dark ->
      grass < most_grass_in_cave && dark >= least_dark_overhead
  | _ -> false

let read m =
  Option.bind (lead m) (fun lead ->
      if lead >= least_lead then Some Grass
      else if lead <= -.least_lead && in_cave m then Some Cave_stone
      else None)
