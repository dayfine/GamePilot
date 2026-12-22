module G = Sv_rules.Keyframe_gate
module K = Wire.Keyframe_match

type watch = {
  probes : Wire.probe_spec list;
  read : Effects.measurements -> G.hit list option;
}

let probe_id = "keyframe"
let landmark_assets = "src/games/pokemon/sv/assets/landmarks/"

(* Boxes as the gate's tuning measured them, in 640 x 360 pixels: features
   from rows above 250, less the player and the minimap. *)
type study_box = { left : float; top : float; width : float; height : float }

let study_w = 640.
let study_h = 360.
let kept_rows = 250.
let player = { left = 270.; top = 120.; width = 100.; height = 240. }
let minimap = { left = 500.; top = 230.; width = 140.; height = 130. }

let picture_box b : K.box =
  {
    x = b.left /. study_w;
    y = b.top /. study_h;
    w = b.width /. study_w;
    h = b.height /. study_h;
  }

let min_dt_ms = 200.
let box : Wire.box = { x = 0.; y = 0.; w = 1.; h = kept_rows /. study_h }

let probe references =
  Result.map
    (fun params ->
      Wire.keyframe_match_probe ~id:probe_id ~box ~delivery:Latest params)
    (K.params
       ~exclude:(List.map picture_box [ player; minimap ])
       ~min_dt_ms references)

let hit_of (h : K.hit) : G.hit =
  { inliers = h.inliers; dx = h.dx; dy = h.dy; scale = h.scale; rot = h.rot }

let hits_of = function
  | Wire.Keyframe_match hits -> Some (List.map hit_of hits)
  | _ -> None

let upload (r : G.reference) =
  Result.map Effects.upload_template
    (Result.map_error
       (fun _ -> "key frame " ^ r.image ^ " does not load")
       (Repo_io.Repo_files.read_bytes (landmark_assets ^ r.image)))

let rec upload_all = function
  | [] -> Ok []
  | r :: rest ->
      Result.bind (upload r) (fun hash ->
          Result.map (fun hashes -> hash :: hashes) (upload_all rest))

let read m = Option.bind (Effects.probe m probe_id) hits_of

let watch (gate : G.t) =
  let open Result in
  bind (upload_all gate.references) (fun hashes ->
      map (fun spec -> { probes = [ spec ]; read }) (probe hashes))
