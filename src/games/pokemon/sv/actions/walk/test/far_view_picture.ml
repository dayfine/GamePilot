let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let blob ~x ~y ~h : Wire.Blob_find.blob =
  {
    filter = 0;
    x;
    y;
    w = 3.;
    h;
    fill = 1.;
    stray = None;
    score = None;
    overlap = None;
    ground = None;
  }

(* Each strip of the edge's reader is looked at from here up. *)
let foot = 990.
let found id blobs : string * Wire.probe_result = (id, Find { blobs })

let shows ~at_ms ~edge_row : Effects.measurements =
  let grass row = blob ~x:0. ~y:row ~h:(foot -. row) in
  let strip (p : Wire.probe_spec) =
    found p.id (List.map grass (Option.to_list edge_row))
  in
  {
    seq = 1;
    t_ms = at_ms;
    probes = List.map strip (Sv_readers.Grass_edge.probes ~picture);
  }
