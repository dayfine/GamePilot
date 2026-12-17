open Meadow_geometry
module S = Sv_rules.Keyframe_steer
module K = Meadow_keyframe

type recording = { place : float -> vec; camera : float -> float }

let default_scale : Sv_rules.Keyframe_gate.window = { low = 0.8; high = 1.2 }
let margin_s = 1.5

(* The waypoints' headings hold across their windows (99.56's are flat or
   within 3 degrees end to end): the features they steer on stand far off. *)
let far_scene = 100.
let least_depth = 3.
let least_scale_span = 0.01
let ms_per_s = 1000.

let of_waypoint rec_ (w : S.waypoint) : K.picture =
  let span = float_of_int (w.until_ms - w.from_ms) /. ms_per_s in
  let s = Option.value w.scale ~default:default_scale in
  let depth =
    Float.max least_depth (span /. Float.max least_scale_span (s.high -. s.low))
  in
  let into = Float.min span (Float.max 0. (depth *. (s.high -. 1.))) in
  let at_ms = float_of_int w.from_ms +. (into *. ms_per_s) in
  let a, b = w.heading_deg in
  let wanted = if span <= 0. then a else a +. ((b -. a) *. into /. span) in
  {
    image = w.image;
    at = rec_.place at_ms;
    heading = rec_.camera at_ms -. wanted;
    scene = far_scene;
    depth;
    range = Float.max into (span -. into) +. margin_s;
  }

let of_steer rec_ (steer : S.t) = List.map (of_waypoint rec_) steer.waypoints

(* Run 99.48-1 at the spot: the near picture 21 degrees left, the far one 10
   right at a scale of 1.08. *)
let near_yaw = -21.
let far_yaw = 10.
let far_scale = 1.08
let near_depth = 5.
let near_range = 4.
let far_depth = 30.
let far_range = 12.

type approach = { depth : float; range : float; near_s : float; far_s : float }

(* The approach pictures: taken 1 s and 4 s before the spot. *)
let approach = { depth = 8.; range = 4.; near_s = 1.; far_s = 4. }

let picture image ~at ~heading ~depth ~range : K.picture =
  { image; at; heading; scene = depth; depth; range }

let behind spot heading s = sub spot (scale s (dir heading))

(* Big-tree / trunk-and-rock arrival picture taken at the spot (99.58-2; held
   out on 99.47-4, 99.58-1 and console trials 1-2): scale drops ~0.15/s with
   distance (depth 6.5: 1.68 at ~4.5 s, 1.13-1.17 at ~0.8 s), out to ~7.5 s. *)
let big_tree_depth = 6.5
let big_tree_range = 7.5

let at_spot ~spot ~heading =
  let far_heading = heading -. far_yaw in
  let far_scene = add spot (scale (far_scale *. far_depth) (dir far_heading)) in
  [
    picture "area-zero-rock-spot-big-tree-frame.png" ~at:spot ~heading
      ~depth:big_tree_depth ~range:big_tree_range;
    picture "area-zero-rock-spot-mid-frame.png"
      ~at:(behind spot heading approach.far_s)
      ~heading ~depth:approach.depth ~range:big_tree_range;
    picture "area-zero-rock-spot-ref-near.png" ~at:spot
      ~heading:(heading -. near_yaw) ~depth:near_depth ~range:near_range;
    picture "area-zero-rock-spot-ref-far.png"
      ~at:(behind far_scene far_heading far_depth)
      ~heading:far_heading ~depth:far_depth ~range:far_range;
    picture "area-zero-rock-spot-approach-1s.png"
      ~at:(behind spot heading approach.near_s)
      ~heading ~depth:approach.depth ~range:approach.range;
    picture "area-zero-rock-spot-approach-4s.png"
      ~at:(behind spot heading approach.far_s)
      ~heading ~depth:approach.depth ~range:approach.range;
  ]

let rock_spot rec_ steer ~spot ~heading =
  let spots = at_spot ~spot ~heading in
  let has (p : K.picture) =
    List.exists (fun (q : K.picture) -> q.image = p.image) spots
  in
  spots @ List.filter (fun p -> not (has p)) (of_steer rec_ steer)
