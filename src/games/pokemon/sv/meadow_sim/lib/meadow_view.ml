open Meadow_geometry
open Meadow_world

(* Where a thing stands from the player, along and to the right of the camera's
   view. *)
let from_player w at =
  let gap = sub at w.player in
  (dot gap (dir w.camera), dot gap (dir (right_of w.camera)))

let blind : Sv_walk.Dodge_sticks.seen =
  {
    pokemon = [];
    landmark = [];
    ground = None;
    marks = [];
    curious = [];
    rocks = [];
    keyframe = None;
  }

let centre_x = 960.
let centre_y = 540.
let frame_w = 1920.
let frame_h = 1080.
let min_depth = 0.25

(* The pixel of a point [up] above the ground at ([ahead], [side]). *)
let pixel w ~ahead ~side ~up =
  let c = w.cam in
  let p = radians c.pitch_deg in
  let height =
    c.behind *. tan (p +. atan ((c.feet_row -. centre_y) /. c.focal))
  in
  let far = ahead +. c.behind and drop = height -. up in
  let depth = (far *. cos p) +. (drop *. sin p) in
  if depth < min_depth then None
  else
    let down = (drop *. cos p) -. (far *. sin p) in
    Some
      ( centre_x +. (c.focal *. side /. depth),
        centre_y +. (c.focal *. down /. depth),
        depth )

type box = { x : float; y : float; w : float; h : float }

let min_side_px = 3.

let box_of w thing =
  let ahead, side = from_player w thing.at and s = size thing.kind in
  (* The camera rides level with the player, whatever the ground does. *)
  let base = s.base +. dot (sub thing.at w.player) w.tilt in
  match
    (pixel w ~ahead ~side ~up:base, pixel w ~ahead ~side ~up:(base +. s.tall))
  with
  | Some (u, bottom, depth), Some (_, top, _) ->
      let half = w.cam.focal *. s.wide /. 2. /. depth in
      let x0 = Float.max 0. (u -. half)
      and x1 = Float.min frame_w (u +. half) in
      let y0 = Float.max 0. top and y1 = Float.min frame_h bottom in
      if x1 -. x0 < min_side_px || y1 -. y0 < min_side_px then None
      else Some { x = x0; y = y0; w = x1 -. x0; h = y1 -. y0 }
  | _ -> None

let fill = 0.35
let min_area = 100.
let grass_ring = 0.8

let blob (b : box) : Wire.Blob_find.blob =
  {
    filter = 0;
    x = b.x;
    y = b.y;
    w = b.w;
    h = b.h;
    fill;
    stray = None;
    score = None;
    overlap = None;
    ground = Some grass_ring;
  }

let read_as_herd w thing (b : box) =
  distance thing.at w.player <= thing.unseen_beyond
  && b.w *. b.h *. fill >= min_area
  && Random.State.float w.rng 1. < w.herd_colour thing.kind

let herd_blob w thing =
  match box_of w thing with
  | Some b when read_as_herd w thing b -> Some (thing, blob b)
  | _ -> None

let herd_blobs w = List.filter_map (herd_blob w) w.things
let mark_px = { x = 8.; y = 60.; w = 16.; h = 60. }
let mark_above = 0.15
let mark_solid = 0.8

let on_frame u v =
  u -. mark_px.x >= 0.
  && u +. mark_px.x <= frame_w
  && v -. mark_px.y >= 0.
  && v <= frame_h

let mark_at u v : Sv_readers.Alert_mark.mark =
  {
    x = u -. mark_px.x;
    y = v -. mark_px.y;
    w = mark_px.w;
    h = mark_px.h;
    solid = mark_solid;
    ring = mark_solid;
  }

(* The mark shows above a Pokémon for [alert_ms] after it noticed the player. *)
let mark w thing =
  let ahead, side = from_player w thing.at and s = size thing.kind in
  match pixel w ~ahead ~side ~up:(s.base +. s.tall +. mark_above) with
  | Some (u, v, _) when on_frame u v -> Some (mark_at u v)
  | _ -> None

let showing w thing =
  match thing.noticed_at with
  | Some at -> w.t_ms < at +. alert_ms
  | None -> false

let marks w =
  List.filter_map
    (fun thing -> if showing w thing then mark w thing else None)
    w.things

(* A "?" is drawn where a "!" would be; its hook is about as tall as wide. *)
let hook_px = { x = 12.; y = 40.; w = 24.; h = 40. }
let hook_solid = 0.4

let hook_at (m : Sv_readers.Alert_mark.mark) : Sv_readers.Curious_mark.mark =
  {
    x = m.x +. (m.w /. 2.) -. hook_px.x;
    y = m.y +. m.h -. hook_px.y;
    w = hook_px.w;
    h = hook_px.h;
    solid = hook_solid;
    ring = hook_solid;
  }

let curious_marks w =
  List.filter_map
    (fun thing ->
      if asking w thing then Option.map hook_at (mark w thing) else None)
    w.things

(* Ground not to run on, as a reader of the walking view would give it: points
   [ground_step] apart along each hazard's edges that the camera shows within
   [ground_reach] of the player. *)
let ground_step = 0.2
let ground_reach = 3.

let along_edge a b =
  let n = int_of_float (Float.ceil (distance a b /. ground_step)) in
  List.init (max 1 n) (fun i ->
      add a (scale (float_of_int i /. float_of_int (max 1 n)) (sub b a)))

let edges (h : hazard) =
  let rec pairs = function
    | a :: (b :: _ as rest) -> (a, b) :: pairs rest
    | _ -> []
  in
  match (h.what, h.points) with
  | Rock, (first :: _ as ps) -> pairs (ps @ [ first ])
  | _, ps -> pairs ps

let shown w p =
  let ahead, side = from_player w p in
  match pixel w ~ahead ~side ~up:0. with
  | Some (u, _, _)
    when u >= 0. && u <= frame_w && Float.hypot ahead side <= ground_reach ->
      Some ({ ahead; side } : Sv_walk.Overworld_camera.pokemon)
  | _ -> None

(* The points of a world's hazards, worked out once per hazard list. *)
let sampled = ref ([], [])

let ground_points hazards =
  match !sampled with
  | hs, points when hs == hazards -> points
  | _ ->
      let points =
        List.concat_map
          (fun h -> List.concat_map (fun (a, b) -> along_edge a b) (edges h))
          hazards
      in
      sampled := (hazards, points);
      points

let ground w =
  List.filter_map
    (fun p -> if distance p w.player <= ground_reach then shown w p else None)
    (ground_points w.hazards)

(* The sectors' reading a ground reader of the walking camera would give: in
   each, the nearest point of a drop's or a wall's line within reach, ahead of
   the player. Rocks (areas) are left out: the reader is for where the grass
   ends, not for a boulder standing on it. *)
module Edges = Sv_walk.Edge_sectors

let edge_kind (h : hazard) : Edges.what option =
  match h.what with Drop -> Some Drop | Wall -> Some Wall | Rock -> None

let nearer (s : Edges.sector) what ahead : Edges.sector =
  if s.what = Open || ahead < s.ahead then { what; ahead } else s

let half_turn_deg = 180.

(* The reading with one more point of a drop's or wall's line. *)
let with_point w what (t : Edges.t) p =
  let ahead, side = from_player w p in
  let d = Float.hypot ahead side in
  let deg = Float.atan2 side ahead *. half_turn_deg /. Float.pi in
  match Edges.sector_of deg with
  | _ when ahead <= 0. || d > Edges.reach -> t
  | Some `Left -> { t with left = nearer t.left what d }
  | Some `Centre -> { t with centre = nearer t.centre what d }
  | Some `Right -> { t with right = nearer t.right what d }
  | None -> t

let with_hazard w t (h : hazard) =
  match edge_kind h with
  | None -> t
  | Some what ->
      List.fold_left (with_point w what) t
        (List.concat_map (fun (a, b) -> along_edge a b) (edges h))

let edge_sectors w = List.fold_left (with_hazard w) Edges.open_ground w.hazards

let ground_read w ~edges =
  if edges then Edges.rocks (edge_sectors w)
  else if Sys.getenv_opt "MEADOW_SIM_GROUND" = None then []
  else ground w
