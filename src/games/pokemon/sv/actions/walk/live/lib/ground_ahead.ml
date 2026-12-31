module Estimate = Sv_place.Walk_estimate
module Distance_gained = Sv_ground_shape.Distance_gained
module Last_second = Sv_ground_shape.Last_second
module Seen_points = Sv_ground_shape.Seen_points
open Sv_readers

type t = {
  picture : Wire.box;
  shown_since : float option;
  read_ms : float;
  looks : Last_second.t;
  run : Distance_gained.t;
  near : Sv_ways.Way_shown.near option;
}

let start ~picture =
  {
    picture;
    shown_since = None;
    read_ms = Float.neg_infinity;
    looks = Last_second.nothing;
    run = Distance_gained.start;
    near = None;
  }

let shifts_id = "sv.ground_ahead.shifts"
let grass_id = "sv.ground_ahead.grass"

(* Of a stronger colour than {!Floor_underfoot} asks for, and however dark. *)
let grass = Switch.Find_probe.filter { min = 0xff235a00; max = 0xff55ffff }

(* The ground the player runs on to next. *)
let next : Switch.Native_box.t = { x = 600; y = 420; w = 720; h = 240 }
let least_area = 50.
let step = 4

(* Far enough apart that the ground close by has moved well. *)
let min_dt_ms = 200.

(* How far the camera moves in a second of running, in its heights. *)
let heights_a_second = 2.43

type guess = {
  dip_deg : float;  (** how far the camera looks down *)
  way_deg : float;  (** which way the player runs, to the right of its view *)
}

(* The daemon starts its search from each of these and keeps, point by point,
   what fits best: a run away from the camera, and a dodge or a turn across its
   view, which it follows only when started near it. *)
let guesses =
  [
    { dip_deg = 20.; way_deg = 0. };
    { dip_deg = 8.; way_deg = -45. };
    { dip_deg = 8.; way_deg = 45. };
  ]

let level_ground { dip_deg; way_deg } : Wire.Pixel_shifts.plane =
  let dip = Sv_ground_shape.Space.radians dip_deg in
  let way = Sv_ground_shape.Space.radians way_deg in
  let along = heights_a_second *. cos way in
  {
    up = (0., -.cos dip, -.sin dip);
    move_per_s =
      (heights_a_second *. sin way, -.sin dip *. along, cos dip *. along);
  }

let held { picture; _ } =
  match
    Wire.Pixel_shifts.params ~step
      ~planes:(List.map level_ground guesses)
      ~min_dt_ms ~focal:Sv_rules.Camera_focal.widths ()
  with
  | Error _ -> []
  | Ok params ->
      [
        Wire.pixel_shifts_probe ~id:shifts_id ~box:picture ~delivery:Every
          params;
      ]

let probes t =
  Switch.Find_probe.probe ~picture:t.picture ~id:grass_id next
    (Wire.Blob_find.params ~hsv:true ~filters:[ grass ] ~min_area:least_area ())

let grass_share m =
  Standout_shapes.pixels_of_all (Switch.Find_probe.read m grass_id)
  /. float_of_int (next.w * next.h)

let camera_at tilt =
  let view = Tilted_camera.view ~tilt in
  { Sv_ground_shape.Ground_points.behind = view.behind; height = view.height }

let same_shift (s : Wire.Pixel_shifts.shift) : Seen_points.shift =
  { dx = s.dx; dy = s.dy; miss = s.miss }

let seen (s : Wire.Pixel_shifts.t) =
  Seen_points.read
    {
      taken_ms = s.t_ms;
      since_ms = s.dt_ms;
      step;
      cols = s.cols;
      shifts = Array.map same_shift s.shifts;
    }

let ground estimate m ~taken_ms looks : Sv_ways.Way_shown.near =
  let shown_ms = Estimate.shown_ms estimate taken_ms in
  {
    at_ms = taken_ms;
    camera = (Estimate.at estimate ~t_ms:shown_ms).heading;
    ways = Sv_ground_shape.Ways_ahead.read (Last_second.points looks);
    grass = grass_share m;
  }

(* With fewer points agreeing, the sticks tell the turn better. *)
let least_agreeing = 0.8

let with_turn estimate (seen : Seen_points.t) =
  if seen.share < least_agreeing then estimate
  else
    let deg = Sv_ground_shape.Space.degrees seen.move.turn in
    Estimate.turn_read estimate ~from_ms:(seen.t_ms -. seen.dt_ms)
      ~to_ms:seen.t_ms ~deg

let read t estimate m (shifts : Wire.Pixel_shifts.t) =
  let looks, run, estimate =
    match seen shifts with
    | None -> (Last_second.nothing, t.run, estimate)
    | Some seen ->
        ( Last_second.add ~camera_at t.looks seen,
          Distance_gained.add ~camera_at t.run seen,
          with_turn estimate seen )
  in
  let near = Some (ground estimate m ~taken_ms:shifts.t_ms looks) in
  ({ t with read_ms = shifts.t_ms; looks; run; near }, estimate)

(* Between two pictures of the overworld, with nothing else shown meanwhile. *)
let is_of_the_run (shifts : Wire.Pixel_shifts.t) ~since =
  shifts.t_ms -. shifts.dt_ms >= since

let look t estimate (m : Effects.measurements) =
  let since = Option.value t.shown_since ~default:m.t_ms in
  let t = { t with shown_since = Some since } in
  match Effects.probe m shifts_id with
  | Some (Wire.Pixel_shifts shifts)
    when shifts.t_ms > t.read_ms && is_of_the_run shifts ~since ->
      read t estimate m shifts
  | _ -> (t, estimate)

let hidden t = { t with shown_since = None; near = None }
let near t = t.near
let gained t = Distance_gained.in_ms Distance_gained.kept_ms t.run
