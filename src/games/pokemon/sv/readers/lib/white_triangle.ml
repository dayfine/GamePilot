let template = "src/games/pokemon/sv/assets/templates/white_triangle.png"
let id = "sv.white_triangle"

let area =
  Switch.Native_box.of_fractions
    { left = 0.946; top = 0.029; width = 0.013874; height = 0.024668 }

(* The fork's four bands, each its own mask, then the template's own range
   (ours). On the gym's capture the triangle's 240-up core is 92 pixels, under
   the least area of 100, and no other band holds more of it, so the fork's
   bands alone never see it; in 200 to 255 it is a 16 x 16 blob of 136 pixels
   scoring 36.5 (limit 50). The screens before the hide-and-seek give no blob
   in the box. *)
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
