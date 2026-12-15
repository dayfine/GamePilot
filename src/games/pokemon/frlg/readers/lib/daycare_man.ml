(* The fork's boxes, fractions of the game picture (GAME_BOX), and the ratios
   it gives each [is_solid]. *)
let grass_ratio : Wire.rgb = { r = 0.200; g = 0.447; b = 0.353 }
let man_id = "daycare_man.man"

let man_box : Wire.box =
  { x = 0.741827; y = 0.492067; w = 0.052404; h = 0.009375 }

let anchors : (string * Wire.box * Wire.rgb) list =
  [
    ( "daycare_man.grass",
      { x = 0.345047; y = 0.798244; w = 0.079690; h = 0.056954 },
      grass_ratio );
    ( "daycare_man.puddle",
      { x = 0.892758; y = 0.025567; w = 0.059451; h = 0.091126 },
      { r = 0.160; g = 0.344; b = 0.496 } );
    ( "daycare_man.sand",
      { x = 0.103447; y = 0.513473; w = 0.026563; h = 0.030375 },
      { r = 0.403; g = 0.396; b = 0.201 } );
    ( "daycare_man.roof",
      { x = 0.744762; y = 0.767868; w = 0.007590; h = 0.127197 },
      { r = 0.625; g = 0.228; b = 0.147 } );
  ]

let anchor_ids = List.map (fun (id, _, _) -> id) anchors

let probes =
  Solid_color.probe ~id:man_id man_box
  :: List.map (fun (id, box, _) -> Solid_color.probe ~id box) anchors

let max_distance = 0.25
let max_stddev_sum = 20.

let solid m id ratio =
  Solid_color.holds m id
    (Solid_color.is_solid ~ratio ~max_distance ~max_stddev_sum)

let scene m = List.for_all (fun (id, _, ratio) -> solid m id ratio) anchors

(* A missing man probe is not an egg: [holds] is false on it, so check it was
   measured before reading "not grass". *)
let egg_waiting m =
  scene m
  && Option.is_some (Solid_color.read m man_id)
  && not (solid m man_id grass_ratio)
