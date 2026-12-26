type t =
  | Warm
  | Red
  | Pink
  | Vivid_blue
  | Soft_blue
  | Pale
  | Violet
  | Light_violet
  | Yellow
  | Orange
  | Light_blue
  | Hot_pink
  | Olive
  | Wall_paint

(* OpenCV 8-bit HSV, 0xffHHSSVV (hue in half degrees), cut where a wild Pokémon
   and a person part: a shaded Girafarig is hue 22, V 75; a Corviknight 112-115
   with S over 145, a companion's shirt 110-115 with S under 130. *)
let filter = Switch.Find_probe.filter
let warm = filter { min = 0xff0e5a28; max = 0xff21ffff }

(* The greener part of {!warm}: all of a research station's yellow walls and
   door frames, the edges of a Girafarig's and a Raichu's yellow. *)
let wall_paint = filter { min = 0xff1c5a28; max = 0xff21ffff }
let red = filter { min = 0xff003c32; max = 0xff0dffff }
let pink = filter { min = 0xffa03c32; max = 0xffb3ffff }
let vivid_blue = filter { min = 0xff6d9132; max = 0xff82ffff }
let soft_blue = filter { min = 0xff65373c; max = 0xff9f90ff }
let pale = filter { min = 0xff00005a; max = 0xffb336ff }

(* Grass, blue flowers, water and rock stop at hue 112; a Venomoth, an Espeon
   and a Chansey go past it. *)
let violet = filter { min = 0xff711e3c; max = 0xff9f90ff }

(* Only what is violet and light: a shape of its own, whatever stands behind it
   ({!Violet_body}). Shaded path and rock stop at hue 111, a shaded Venomoth's
   median is 114 to 118: of the thresholds this hue alone has no room, one less
   reads rock. *)
let light_violet = filter { min = 0xff711c8c; max = 0xff8c50ff }

(* The player's brown hair is hue 10 to 18, V under 110: the yellow starts past
   its hue, the orange over its V. A shaded Girafarig is hue 22 to 27, V 78 and
   more. *)
let yellow = filter { min = 0xff137846; max = 0xff1cffff }
let orange = filter { min = 0xff047878; max = 0xff12ffff }
let light_blue = filter { min = 0xff5f55c8; max = 0xff6dbeff }
let hot_pink = filter { min = 0xffa555c8; max = 0xffb3aaff }
let olive = filter { min = 0xff1d7896; max = 0xff21ffff }

(* In the probe's order, by which its blobs name their filter. *)
let in_order =
  [
    (Warm, warm);
    (Red, red);
    (Pink, pink);
    (Vivid_blue, vivid_blue);
    (Soft_blue, soft_blue);
    (Pale, pale);
    (Violet, violet);
    (Light_violet, light_violet);
    (Yellow, yellow);
    (Orange, orange);
    (Light_blue, light_blue);
    (Hot_pink, hot_pink);
    (Olive, olive);
    (Wall_paint, wall_paint);
  ]

let filters = List.map snd in_order

let of_blob (b : Wire.Blob_find.blob) =
  Option.map fst (List.nth_opt in_order b.filter)

let is colour b = of_blob b = Some colour
let among colours b = List.exists (fun colour -> is colour b) colours
