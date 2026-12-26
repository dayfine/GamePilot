open Dodge_walk

(* The recording's ms a frame of a batch sent at [start] is at: the way made
   along the line counts, as the batch's time left is reckoned. *)
let recording_ms (state : state) ~start ~t_ms =
  float_of_int state.played_ms
  +.
  if state.tail then 0.
  else Pokemon_dodge.progress ~deg:state.deg ~ms:(t_ms -. start)

(* The recording's own camera turn between two of its ms. *)
let turned setup ~from_ms ~to_ms =
  Sv_nav.Recorded_path.camera_turn ~yaw:setup.yaw setup.recording ~from_ms
    ~to_ms

(* The camera tapped back onto the heading the waypoint key frames want
   (Sv_rules.Keyframe_steer), once the last tap has settled, on a reading not
   already steered on; a followed landmark steers instead when there is one. *)
module S = Sv_rules.Keyframe_steer

(* The waypoint the reading steers on, kept as the latest that held. *)
let steer_reading (setup : setup) steer ~at_ms hits =
  let read =
    S.read steer ~reached:!(setup.steer_reached) ~turned:(turned setup) ~at_ms
      (S.steer_hits setup.keyframe hits)
  in
  Option.iter
    (fun (c : S.correction) ->
      setup.steer_reached := max !(setup.steer_reached) c.waypoint)
    read;
  read

let steering_tap (setup : setup) deg : Walk_camera_taps.tap =
  {
    side = (if deg > 0. then 1. else -1.);
    up = 0.;
    ms = S.tap_ms ~rate_deg_per_ms:setup.yaw.running deg;
  }

(* Only fire small camera steering taps when walking close to straight ahead so
   a mid-dodge return does not stack with a camera tap; large heading errors
   (>= 15 deg) still correct immediately rather than letting the walk drift
   into a wall. *)
let max_steer_dodge_deg = 15.
let urgent_steer_deg = 15.

let steer_from (setup : setup) (w : watch) ~(state : state) steer ~at_ms hits =
  match steer_reading setup steer ~at_ms hits with
  | Some c
    when Float.abs state.deg <= max_steer_dodge_deg
         || Float.abs c.off_deg >= urgent_steer_deg ->
      Option.iter
        (fun deg ->
          w.tap <- Some (steering_tap setup deg);
          w.steer <- Some (c, hits))
        (S.steer_deg steer c)
  | _ -> ()

let steer_tap (setup : setup) (w : watch) ~start ~(state : state) ~t_ms
    (seen : seen) =
  match (setup.steer, seen.keyframe, setup.follow) with
  | Some steer, Some hits, None
    when t_ms >= state.tap_ready_at +. S.reading_lag_ms
         && t_ms >= state.blind_until
         && state.steered_on <> Some hits ->
      steer_from setup w ~state steer
        ~at_ms:(recording_ms state ~start ~t_ms)
        hits
  | _ -> ()
