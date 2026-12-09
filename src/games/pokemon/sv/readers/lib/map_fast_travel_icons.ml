(* In the fork's readable part of the map (box, the same as
   Map_pokecenter_icons.box), the blobs of white (each channel 180 to 255) of
   min_area pixels or more that the fork's matcher takes: the template, aspect
   within 0.8 to 1.2 and fill within 0.9 to 1.4 of the template's, a score
   under 95. The fork keeps the score under 80 and the blob at 150 pixels or
   more so a registered Center's wing badge is not read as one; a frame 10 %
   darker leaves the icon's wing 125 pixels and a score of 79, while a badge
   scores 93 to 105 with 111 to 147 pixels. *)
type icon = Map_pokecenter_icons.icon = { x : float; y : float }

let template = "src/games/pokemon/sv/assets/templates/fast_travel_icon.png"
let id = "sv.map_fast_travel_icons"
let box = Map_pokecenter_icons.box
let white = Switch.Find_probe.filter { min = 0xffb4b4b4; max = 0xffffffff }
let min_area = 100.
let max_score = 95.

(* The crop of FastTravelIcon-Template.png with the matcher's range
   (200, 200, 200) to (255, 255, 255), and the matcher's bounds. *)
let fast_travel : Switch.Blob_template.t =
  {
    width = 23;
    height = 21;
    fill = 0.302277;
    aspect_lower = 0.8;
    aspect_upper = 1.2;
    fill_lower = 0.9;
    fill_upper = 1.4;
  }

let probes ~picture ~template =
  Switch.Find_probe.probe ~template ~picture ~id box
    (Wire.Blob_find.params ~filters:[ white ] ~min_area ())

let is_icon = Switch.Blob_template.matches fast_travel ~max_score
let half = 0.5

let centre (b : Wire.Blob_find.blob) =
  { x = b.x +. (b.w *. half); y = b.y +. (b.h *. half) }

let read m =
  Switch.Find_probe.read m id |> List.filter is_icon |> List.map centre

(* A registered Center's wing badge sits on its icon's corner, about 20 px
   from the icon's centre at 1080p. *)
let badge_px = 40.

let near_centre centres (i : icon) =
  List.exists
    (fun (c : Map_pokecenter_icons.icon) ->
      Float.hypot (i.x -. c.x) (i.y -. c.y) <= badge_px)
    centres

let away_from_centres ~centres icons =
  List.filter (fun i -> not (near_centre centres i)) icons

let read_away_from_centres m =
  away_from_centres ~centres:(Map_pokecenter_icons.read m) (read m)
