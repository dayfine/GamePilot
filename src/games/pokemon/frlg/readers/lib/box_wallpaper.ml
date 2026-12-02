let border_id = "box_wallpaper.title_border"
let border_box = Game_pixels.box { x = 162.; y = 17.; w = 32.; h = 2. }
let border_probe = Solid_color.probe ~id:border_id border_box

let probes =
  [
    border_probe;
    Pc_box_screen.title_sky_probe;
    Pc_box_screen.title_ground_probe;
  ]

(* Midpoint of mGBA Stars (polkadot_p1_box13.png) and Switch console B Stars
   (2026-11-30-01-box-census-testing-6 kept-box-3-1.png). *)
let stars_border : Wire.rgb = { r = 219.; g = 102.; b = 191. }
let stars_sky : Wire.rgb = { r = 100.; g = 130.; b = 189. }
let stars_ground : Wire.rgb = { r = 111.; g = 131.; b = 184. }
let max_stars_distance = 75.

let distance (a : Wire.rgb) (b : Wire.rgb) =
  Float.sqrt
    (((a.r -. b.r) ** 2.) +. ((a.g -. b.g) ** 2.) +. ((a.b -. b.b) ** 2.))

let max_dist (border : Solid_color.stats) (sky : Solid_color.stats)
    (ground : Solid_color.stats) =
  let d1 = distance border.mean stars_border in
  let d2 = distance sky.mean stars_sky in
  let d3 = distance ground.mean stars_ground in
  max d1 (max d2 d3)

let stars_distance m =
  let b = Solid_color.read m border_id in
  let s = Solid_color.read m Pc_box_screen.title_sky_id in
  let g = Solid_color.read m Pc_box_screen.title_ground_id in
  match (b, s, g) with
  | Some border, Some sky, Some ground -> Some (max_dist border sky ground)
  | _ -> None

let stars m = Option.map (fun d -> d <= max_stars_distance) (stars_distance m)
