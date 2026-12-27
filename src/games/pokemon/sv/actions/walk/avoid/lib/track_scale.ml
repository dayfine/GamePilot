(* The camera's errors. One pixel row of the feet is [range²/px_range] of
   range; the reader's rows are off by about [feet_px], its columns by
   [side_px]. Range is from the camera, [behind] the player. *)
type camera = {
  px_range : float;
  feet_px : float;
  side_px : float;
  focal_px : float;
  behind : float;
  least_side : float;
}

(* The camera about 1.07 s above the ground. *)
let fixed_camera =
  {
    px_range = 1500.;
    feet_px = 5.;
    side_px = 3.;
    focal_px = 1400.;
    behind = 1.9;
    least_side = 0.05;
  }

(* Half the camera's view across, as a slope from [slope_from] behind the
   player, and the nearest it shows ahead, with a margin for a Pokémon cut by
   the frame's side. *)
type view = { slope : float; slope_from : float; from : float }

type t = {
  camera : camera;
  view : view;
  confirm_over_ms : float;
  confirm_within_ms : float;
  forget_in_view_ms : float;
  forget_out_of_view_ms : float;
  speed_after_ms : float;
  closing_sigmas : float;
  other_sigmas : float;
  new_after_ms : float;
  never : float;
  in_line : float option;
  or_stands : bool;
}

let fixed =
  {
    camera = fixed_camera;
    view = { slope = 0.55; slope_from = 0.; from = 0.8 };
    confirm_over_ms = 0.;
    confirm_within_ms = 300.;
    forget_in_view_ms = 500.;
    forget_out_of_view_ms = 5000.;
    speed_after_ms = 0.;
    closing_sigmas = 1.;
    other_sigmas = 2.;
    new_after_ms = 0.;
    never = 3.;
    in_line = None;
    or_stands = false;
  }

(* How far across the line of sight to a track a sighting may be and still be
   of it. *)
let same_line = 0.35

(* Distances by the tilt are shorter: the camera about 0.5 s above the ground
   and 0.7 s behind the player. A blob read many times from one picture is one
   sighting, and a track kept long out of view travels along beside the walk.
   A first sighting lasts to the next look, a believed Pokémon through one that
   misses it. *)
let by_tilt =
  {
    camera =
      {
        fixed_camera with
        px_range = 630.;
        focal_px = Sv_rules.Camera_focal.full_hd_px;
        behind = 0.7;
      };
    view = { slope = 0.65; slope_from = 0.7; from = 0. };
    confirm_over_ms = 150.;
    confirm_within_ms = 450.;
    forget_in_view_ms = 850.;
    forget_out_of_view_ms = 1500.;
    speed_after_ms = 600.;
    closing_sigmas = 2.;
    other_sigmas = 3.;
    new_after_ms = 200.;
    never = 1.5;
    in_line = Some same_line;
    or_stands = true;
  }

(* The variance, along and across the camera's view, of a sighting [ra] ahead of
   the player and [rc] to their side. *)
let measured_variance camera (ra, rc) =
  let z = Float.hypot ra rc +. camera.behind in
  let range = camera.feet_px *. z *. z /. camera.px_range
  and side =
    Float.max camera.least_side (camera.side_px *. z /. camera.focal_px)
  in
  let bearing = Float.atan2 rc (Float.max 0. ra +. camera.behind) in
  let cs = cos bearing and sn = sin bearing in
  let r2 = range *. range and s2 = side *. side in
  ((r2 *. cs *. cs) +. (s2 *. sn *. sn), (r2 *. sn *. sn) +. (s2 *. cs *. cs))
