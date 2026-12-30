open Sv_readers

let edge lower = 600. +. lower

let grass ?(lower = 0.) ~picture () =
  let edge = edge lower in
  let below (p : Wire.probe_spec) =
    let blob : Wire.Blob_find.blob =
      {
        filter = 0;
        x = p.box.x *. 1920.;
        y = edge;
        w = p.box.w *. 1920.;
        h = 1080. -. edge;
        fill = 1.;
        stray = None;
        score = None;
        overlap = None;
        ground = None;
      }
    in
    (p.id, Wire.Find { blobs = [ blob ] })
  in
  List.map below (Grass_edge.line_probes ~picture)

let huts ?(lower = 0.) ~right () =
  let edge = edge lower in
  let middle = 960. +. (1260. *. Float.tan (right *. Float.pi /. 180.)) in
  let panel left : Wire.Upright_quads.quad =
    {
      left;
      right = left +. 100.;
      top = (edge -. 100., edge -. 100.);
      bottom = (edge, edge);
      level = 112;
      fit = 0.9;
      over = Some 0.;
    }
  in
  [
    ( Station_huts.probe_id,
      Wire.Upright_quads [ panel (middle -. 100.); panel middle ] );
  ]
