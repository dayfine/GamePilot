(* Differs from the fork: the box reaches the frame's bottom, for a marker on
   the rim behind the player; orange scores under 82 (fork 65: markers score
   42 to 75 in run frames, other blobs 90 or more); yellow scores under 51
   (fork 60) and blobs 40 px a side or more, as under the beam the story's "!"
   marker scores 52 to 74 and the player's 16 px dot 52 against a marker's 35
   to 48. The fork's arrival box (0.717, 0.165) is not read. *)

type marker = { x : float; y : float }

let template = "src/games/pokemon/sv/assets/templates/destination_marker.png"

let yellow_template =
  "src/games/pokemon/sv/assets/templates/destination_marker_yellow.png"

let id = "sv.minimap_destination_marker"
let yellow_id = "sv.minimap_destination_marker_yellow"

let box =
  Switch.Native_box.of_fractions
    { left = 0.815; top = 0.645; width = 0.180; height = 0.355 }

let orange = Switch.Find_probe.filter { min = 0xffb45000; max = 0xffff8246 }
let yellow = Switch.Find_probe.filter { min = 0xffb46400; max = 0xffffbe46 }
let min_area = 150.
let yellow_min_side = 40.
let max_score = 82.
let max_yellow_score = 51.

(* The crops' sizes and fills (the shape's pixels over its box's), and the
   matchers' aspect and area bounds. *)
let orange_shape : Switch.Blob_template.t =
  {
    width = 36;
    height = 40;
    fill = 0.601389;
    aspect_lower = 0.8;
    aspect_upper = 1.2;
    fill_lower = 0.8;
    fill_upper = 1.2;
  }

let yellow_shape =
  { orange_shape with width = 46; height = 51; fill = 0.642796 }

let probes ~picture ~template ~yellow_template =
  let probe ~id ~template params =
    Switch.Find_probe.probe ~template ~picture ~id box params
  in
  probe ~id ~template (Wire.Blob_find.params ~filters:[ orange ] ~min_area ())
  @ probe ~id:yellow_id ~template:yellow_template
      (Wire.Blob_find.params ~filters:[ yellow ] ~min_area
         ~min_size:(yellow_min_side, yellow_min_side)
         ())

let is_marker = Switch.Blob_template.matches orange_shape ~max_score

let is_yellow_marker =
  Switch.Blob_template.matches yellow_shape ~max_score:max_yellow_score

let half = 0.5

let centre (b : Wire.Blob_find.blob) =
  { x = b.x +. (b.w *. half); y = b.y +. (b.h *. half) }

let same_marker_px = 30.
let near a b = Float.hypot (a.x -. b.x) (a.y -. b.y) <= same_marker_px

let read m =
  let found probe_id taken =
    Switch.Find_probe.read m probe_id |> List.filter taken |> List.map centre
  in
  let oranges = found id is_marker in
  let yellows =
    found yellow_id is_yellow_marker
    |> List.filter (fun y -> not (List.exists (near y) oranges))
  in
  oranges @ yellows

let present m = read m <> []
