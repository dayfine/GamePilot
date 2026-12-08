let template = "src/games/pokemon/sv/assets/templates/white_triangle.png"
let id = "sv.white_triangle"

let area =
  Switch.Native_box.of_fractions
    { left = 0.946; top = 0.029; width = 0.013874; height = 0.024668 }

(* The fork's four bands, then 200 to 255 (ours): on our capture the triangle
   is under the least area in each of the fork's bands. *)
let bands =
  List.map Switch.Find_probe.filter
    Switch.Find_probe.
      [
        { min = 0xfff0f0f0; max = 0xffffffff };
        { min = 0xffdcdcdc; max = 0xfff0f0f0 };
        { min = 0xffc8c8c8; max = 0xffdcdcdc };
        { min = 0xffbebebe; max = 0xffd2d2d2 };
        { min = 0xffc8c8c8; max = 0xffffffff };
      ]

let min_area = 100.
let max_score = 50.
let hold_ms = 250.

(* write_find_templates.py's crop of WhiteTriangleIcon-Template.png with the
   matcher's range (200, 200, 200) to white, and the fork's matcher bounds. *)
let triangle : Switch.Blob_template.t =
  {
    width = 15;
    height = 16;
    fill = 0.583333;
    aspect_lower = 0.8;
    aspect_upper = 1.2;
    fill_lower = 0.8;
    fill_upper = 1.4;
  }

let probes ~picture ~template =
  Switch.Find_probe.probe ~template ~picture ~id area
    (Wire.Blob_find.params ~filters:bands ~min_area ())

let shown m =
  List.exists
    (Switch.Blob_template.matches triangle ~max_score)
    (Switch.Find_probe.read m id)

let watcher () =
  let held =
    Screen_graph.Held_screen.held hold_ms (fun m ->
        if shown m then Some () else None)
  in
  fun m -> Option.is_some (held m)
