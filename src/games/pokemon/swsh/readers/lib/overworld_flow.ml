let probe_id = "swsh.overworld_flow"

(* Ground/scene band on 1920x1080 (x: 0.05..0.95, y: 0.55..0.90), avoiding
   HUD edges while giving a 3x2 grid (144x47 px per cell at scale 0.25) so
   median aggregation rejects the centered player sprite and localized NPCs. *)
let ground_box : Switch.Native_box.t = { x = 96; y = 594; w = 1728; h = 378 }
let scale = 0.25
let grid : Wire.Motion_flow.grid = { cols = 3; rows = 2 }

(* SwSh renders at 30 fps on 60 fps capture; a 60 ms stride avoids duplicate-
   frame false zeros and reduces wire.jsonl volume. *)
let min_dt_ms = 60.0

let probes ~picture =
  match Switch.Native_box.probe_box ~picture ground_box with
  | None -> []
  | Some box -> (
      match
        Wire.motion_flow_probe ~scale ~grid ~min_dt_ms ~include_cells:false
          ~id:probe_id ~box ~delivery:Latest ()
      with
      | Ok spec -> [ spec ]
      | Error _ -> [])

let raw m = Motion_flow.Reader.probe m probe_id
let read ~r_min m = Motion_flow.Reader.read ~r_min m probe_id
