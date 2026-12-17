type t = {
  feet_px : float;
  side_px : float;
  drop : float;
  stray_per_frame : float;
}

let quiet = { feet_px = 0.; side_px = 0.; drop = 0.; stray_per_frame = 0. }

(* Rows off by 5 px on average, so one in twenty frames 10 px or more; a
   Pokémon missed in one frame of ten (the herd probe's rate within 3 s); a
   stray blob every 30 frames. *)
let console = { feet_px = 5.; side_px = 3.; drop = 0.1; stray_per_frame = 0.03 }

(* A normal draw, by Box-Muller. *)
let normal rng spread =
  if spread = 0. then 0.
  else
    let u = Float.max epsilon_float (Random.State.float rng 1.) in
    let v = Random.State.float rng 1. in
    spread *. sqrt (-2. *. log u) *. cos (2. *. Float.pi *. v)

let min_side_px = 3.

let blob rng n (b : Wire.Blob_find.blob) =
  if n.drop > 0. && Random.State.float rng 1. < n.drop then None
  else
    let top = b.y +. normal rng n.feet_px
    and bottom = b.y +. b.h +. normal rng n.feet_px in
    let h = Float.max min_side_px (bottom -. top) in
    Some { b with x = b.x +. normal rng n.side_px; y = top; h }

(* A stray lies on the lawn's band of the frame, Pokémon-sized there. *)
type band = { left : float; right : float; near_row : float; far_row : float }

let band = { left = 200.; right = 1720.; near_row = 1000.; far_row = 600. }

type size = { w : float; h : float; fill : float; ring : float }

let stray_size = { w = 40.; h = 50.; fill = 0.35; ring = 0.8 }

let stray_blob u feet : Wire.Blob_find.blob =
  {
    filter = 0;
    x = u -. (stray_size.w /. 2.);
    y = feet -. stray_size.h;
    w = stray_size.w;
    h = stray_size.h;
    fill = stray_size.fill;
    stray = None;
    score = None;
    overlap = None;
    ground = Some stray_size.ring;
  }

let within rng lo hi = lo +. Random.State.float rng (hi -. lo)

let stray rng n =
  if n.stray_per_frame <= 0. || Random.State.float rng 1. >= n.stray_per_frame
  then None
  else
    Some
      (stray_blob
         (within rng band.left band.right)
         (within rng band.far_row band.near_row))
