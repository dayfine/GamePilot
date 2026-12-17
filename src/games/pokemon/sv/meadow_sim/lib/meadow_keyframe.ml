open Meadow_geometry
module K = Wire.Keyframe_match

type picture = {
  image : string;
  at : Meadow_world.vec;
  heading : float;
  scene : float;
  depth : float;
  range : float;
}

let width_px = 640.
let focal_px = Sv_rules.Keyframe_gate.focal_widths *. width_px
let half_view_deg = degrees (atan (width_px /. 2. /. focal_px))
let peak_inliers = 150.

(* A few pixels of jitter in the fit's shift, a little in its scale, a few
   inliers either way. *)
let dx_noise_px = 2.
let scale_noise = 0.02
let inlier_noise = 4.
let none : K.hit = { inliers = 0; dx = 0.; dy = 0.; scale = 0.; rot = 0. }
let jitter rng spread = (Random.State.float rng 2. -. 1.) *. spread

let wrap deg =
  let d = Float.rem (deg +. half_turn) (2. *. half_turn) in
  (if d < 0. then d +. (2. *. half_turn) else d) -. half_turn

let fit (w : Meadow_world.t) p =
  let scene = add p.at (scale p.scene (dir p.heading)) in
  let behind = dot (sub p.at w.player) (dir p.heading) in
  let off = distance w.player p.at in
  let bearing = wrap (heading_of (sub scene w.player) -. w.camera) in
  let share =
    (1. -. (Float.abs bearing /. half_view_deg)) *. (1. -. (off /. p.range))
  in
  let inliers =
    int_of_float
      (Float.round ((peak_inliers *. share) +. jitter w.rng inlier_noise))
  in
  if off > p.range || Float.abs bearing >= half_view_deg || inliers <= 0 then
    none
  else
    let dx_px =
      (focal_px *. tan (radians (-.bearing))) +. jitter w.rng dx_noise_px
    in
    {
      inliers;
      dx = dx_px /. width_px;
      dy = 0.;
      scale = (p.depth +. behind) /. p.depth *. (1. +. jitter w.rng scale_noise);
      rot = 0.;
    }

let unseen image =
  {
    image;
    at = { x = Float.infinity; y = Float.infinity };
    heading = 0.;
    scene = 1.;
    depth = 1.;
    range = 0.;
  }

let find pictures image =
  match List.find_opt (fun p -> p.image = image) pictures with
  | Some p -> p
  | None -> unseen image

let delay_ms = 800.
let every_ms = 250.

type probe = {
  pictures : picture list;
  mutable next_at : float option;
  coming : (float * K.hit list) Queue.t;
  mutable latest : Sv_rules.Keyframe_gate.hit list option;
}

let probe pictures =
  { pictures; next_at = None; coming = Queue.create (); latest = None }

let pictures p = p.pictures
let fresh p = probe p.pictures

let for_gate pictures (g : Sv_rules.Keyframe_gate.t) =
  probe
    (List.map
       (fun (r : Sv_rules.Keyframe_gate.reference) -> find pictures r.image)
       g.references)

let take (w : Meadow_world.t) p =
  match p.next_at with
  | Some at when w.t_ms < at -> ()
  | _ ->
      Queue.push (w.t_ms +. delay_ms, List.map (fit w) p.pictures) p.coming;
      p.next_at <- Some (w.t_ms +. every_ms)

let rec come_through (w : Meadow_world.t) p =
  match Queue.peek_opt p.coming with
  | Some (due, hits) when due <= w.t_ms ->
      ignore (Queue.pop p.coming);
      p.latest <- Sv_walk.Keyframe_watch.hits_of (Wire.Keyframe_match hits);
      come_through w p
  | _ -> ()

let reading p w =
  take w p;
  come_through w p;
  p.latest
