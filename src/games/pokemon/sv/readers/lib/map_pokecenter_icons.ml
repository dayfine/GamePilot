type icon = { x : float; y : float }

let template = "src/games/pokemon/sv/assets/templates/pokecenter_icon.png"
let id = "sv.map_pokecenter_icons"

let box =
  Switch.Native_box.of_fractions
    { left = 0.197; top = 0.182; width = 0.678; height = 0.632 }

let red = Switch.Find_probe.filter { min = 0xff640000; max = 0xffff6464 }
let min_area = 200.
let max_score = 100.

(* The crop of PokeCenterIcon-Template.png with the matcher's range (150, 0, 0)
   to (255, 100, 100), and the matcher's bounds. *)
let pokecenter : Switch.Blob_template.t =
  {
    width = 36;
    height = 36;
    fill = 0.494599;
    aspect_lower = 0.9;
    aspect_upper = 1.1;
    fill_lower = 0.6;
    fill_upper = 1.2;
  }

let probes ~picture ~template =
  Switch.Find_probe.probe ~template ~picture ~id box
    (Wire.Blob_find.params ~filters:[ red ] ~min_area ())

let is_icon = Switch.Blob_template.matches pokecenter ~max_score
let half = 0.5

let centre (b : Wire.Blob_find.blob) =
  { x = b.x +. (b.w *. half); y = b.y +. (b.h *. half) }

let read m =
  Switch.Find_probe.read m id |> List.filter is_icon |> List.map centre
