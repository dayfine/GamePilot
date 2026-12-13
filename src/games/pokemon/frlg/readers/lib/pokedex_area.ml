let marker_x = 104.
let marker_y = 32.
let brown : Wire.rgb = { r = 132.; g = 104.; b = 54. }
let tan : Wire.rgb = { r = 172.; g = 153.; b = 91. }
let max_channel_gap = 22.
let max_stddev_sum = 15.
let max_banner_stddev_sum = 45.

let red : Color_count.range =
  { low = { r = 200; g = 70; b = 40 }; high = { r = 255; g = 205; b = 190 } }

let min_marker_share = 0.75
let sea_id = "pokedex_area.sea"
let land_id = "pokedex_area.land"
let banner_id = "pokedex_area.banner"
let route_id n = Printf.sprintf "pokedex_area.route%d" n

(* Map spots no Kanto marker or the banner covers: sea west of Route 21, land
   south of Route 13; the banner's white left of its text. *)
let sea_box = Game_pixels.box { x = 139.; y = 75.; w = 12.; h = 5. }
let land_box = Game_pixels.box { x = 206.; y = 91.; w = 20.; h = 8. }
let banner_box = Game_pixels.box { x = 143.; y = 66.; w = 8.; h = 5. }

(* pret's marker shapes (8x8, 16x8, 8x16, 16x32, 32x16) and the box inside
   each that its ellipse fills; kept apart from the next route's box. *)
type shape = Circle | Small_h | Small_v | Med_h | Med_v

let inner : shape -> Wire.box = function
  | Circle -> { x = 2.; y = 2.; w = 4.; h = 4. }
  | Small_h -> { x = 5.; y = 2.; w = 6.; h = 4. }
  | Small_v -> { x = 2.; y = 4.; w = 4.; h = 8. }
  | Med_v -> { x = 5.; y = 10.; w = 6.; h = 12. }
  | Med_h -> { x = 8.; y = 4.; w = 16.; h = 8. }

type marker = { route : int; shape : shape; x : float; y : float }

(* sAreaMarkers' DEX_AREA_ROUTE_1 to _25. *)
let markers =
  [
    { route = 1; shape = Small_v; x = 54.; y = 32. };
    { route = 2; shape = Small_v; x = 54.; y = 16. };
    { route = 3; shape = Small_h; x = 61.; y = 12. };
    { route = 4; shape = Small_h; x = 77.; y = 12. };
    { route = 5; shape = Circle; x = 92.; y = 18. };
    { route = 6; shape = Circle; x = 92.; y = 30. };
    { route = 7; shape = Circle; x = 84.; y = 24. };
    { route = 8; shape = Small_h; x = 98.; y = 24. };
    { route = 9; shape = Small_h; x = 98.; y = 12. };
    { route = 10; shape = Small_v; x = 110.; y = 12. };
    { route = 11; shape = Small_h; x = 98.; y = 36. };
    { route = 12; shape = Med_v; x = 106.; y = 25. };
    { route = 13; shape = Small_h; x = 100.; y = 46. };
    { route = 14; shape = Small_v; x = 94.; y = 45. };
    { route = 15; shape = Small_h; x = 85.; y = 52. };
    { route = 16; shape = Circle; x = 68.; y = 24. };
    { route = 17; shape = Med_v; x = 62.; y = 26. };
    { route = 18; shape = Small_h; x = 64.; y = 52. };
    { route = 19; shape = Circle; x = 78.; y = 60. };
    { route = 20; shape = Med_h; x = 55.; y = 58. };
    { route = 21; shape = Small_v; x = 54.; y = 50. };
    { route = 22; shape = Small_h; x = 40.; y = 28. };
    { route = 23; shape = Med_v; x = 38.; y = 4. };
    { route = 24; shape = Circle; x = 92.; y = 4. };
    { route = 25; shape = Med_h; x = 90.; y = -2. };
  ]

let route_box m =
  let i = inner m.shape in
  Game_pixels.box
    { x = marker_x +. m.x +. i.x; y = marker_y +. m.y +. i.y; w = i.w; h = i.h }

let probes =
  [
    Solid_color.probe ~id:sea_id sea_box;
    Solid_color.probe ~id:land_id land_box;
    Solid_color.probe ~id:banner_id banner_box;
  ]
  @ List.map
      (fun m -> Color_count.probe ~id:(route_id m.route) (route_box m) red)
      markers

let near (c : Wire.rgb) (s : Solid_color.stats) =
  let gap a b = Float.abs (a -. b) <= max_channel_gap in
  gap s.mean.r c.r && gap s.mean.g c.g && gap s.mean.b c.b
  && Solid_color.sum s.stddev <= max_stddev_sum

let solid m id color = Solid_color.holds m id (near color)
let area_shown m = solid m sea_id brown && solid m land_id tan

let area_unknown m =
  area_shown m
  && Solid_color.holds m banner_id
       (Solid_color.is_white ~max_stddev_sum:max_banner_stddev_sum)

let marked m marker =
  match Color_count.share m (route_id marker.route) with
  | Some s -> s >= min_marker_share
  | None -> false

let marked_routes m =
  if area_shown m && not (area_unknown m) then
    List.filter (marked m) markers |> List.map (fun mk -> mk.route)
  else []

let roamer_route m = match marked_routes m with [ n ] -> Some n | _ -> None
