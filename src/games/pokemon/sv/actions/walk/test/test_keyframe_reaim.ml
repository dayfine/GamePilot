(* Sv_walk.Keyframe_reaim: after a fled battle, re-aims the camera onto the
   nearest keyframe waypoint. The fake camera turns at [rate_deg_per_ms]; a
   waypoint at [bearing] reads when within 30 degrees of the camera heading. *)
open OUnit2
module G = Sv_rules.Keyframe_gate
module S = Sv_rules.Keyframe_steer
module Reaim = Sv_walk.Keyframe_reaim

let rate = 0.09
let half_view_deg = 30.

let steer : S.t =
  {
    waypoints =
      [
        {
          image = "area-zero-s2-s3-arrow2-wp1.png";
          min_inliers = 18;
          scale = Some { low = 0.75; high = 1.25 };
          from_ms = 400;
          until_ms = 19500;
          heading_deg = (0., 0.);
          tolerance_deg = 4.;
          hold_until_next = false;
        };
      ];
    reaim = true;
    reaim_at_start = false;
  }

let wrap d =
  let d = Float.rem d 360. in
  if d > 180. then d -. 360. else if d < -180. then d +. 360. else d

let hit_at_yaw deg : G.hit =
  {
    inliers = 30;
    dx = tan (deg *. Float.pi /. 180.) *. G.focal_widths;
    dy = 0.;
    scale = 1.;
    rot = 0.;
  }

type camera = { mutable heading : float; mutable turns : int }

let fake ~bearing ~heading =
  let cam = { heading; turns = 0 } in
  let read_hits () =
    match bearing with
    | None -> Some [ { (hit_at_yaw 0.) with inliers = 0 } ]
    | Some b ->
        let off = wrap (cam.heading -. b) in
        if Float.abs off > half_view_deg then
          Some [ { (hit_at_yaw 0.) with inliers = 0 } ]
        else Some [ hit_at_yaw off ]
  in
  let steps : Reaim.game_steps =
    {
      stand_still = ignore;
      read_hits;
      turn =
        (fun ~x ~hold_ms ->
          cam.turns <- cam.turns + 1;
          cam.heading <- cam.heading +. (x *. float_of_int hold_ms *. rate));
      log = ignore;
    }
  in
  (cam, steps)

let no_turn ~from_ms:_ ~to_ms:_ = 0.

(* Regression for testing-15: caught mid-dodge at -40 deg left, far_band
   restores the -40 deg pre-battle heading (scan=false). Keyframe_reaim must
   still recover the waypoint via a narrow sweep rather than walking off at -40. *)
let narrow_sweep_recovers_dodge_heading _ =
  let cam, steps = fake ~bearing:(Some 0.) ~heading:(-40.) in
  assert_bool "ok"
    (Result.is_ok
       (Reaim.run steps ~scan:false ~rate_deg_per_ms:rate steer ~turned:no_turn
          ~at_ms:1000.));
  assert_bool
    (Printf.sprintf "expected heading within 4 deg of 0, got %.1f" cam.heading)
    (Float.abs (wrap cam.heading) <= 4.)

let narrow_sweep_recovers_right_dodge_heading _ =
  let cam, steps = fake ~bearing:(Some 0.) ~heading:40. in
  assert_bool "ok"
    (Result.is_ok
       (Reaim.run steps ~scan:false ~rate_deg_per_ms:rate steer ~turned:no_turn
          ~at_ms:1000.));
  assert_bool
    (Printf.sprintf "expected heading within 4 deg of 0, got %.1f" cam.heading)
    (Float.abs (wrap cam.heading) <= 4.)

let narrow_sweep_restores_heading_when_unseen _ =
  let cam, steps = fake ~bearing:None ~heading:12. in
  assert_bool "ok"
    (Result.is_ok
       (Reaim.run steps ~scan:false ~rate_deg_per_ms:rate steer ~turned:no_turn
          ~at_ms:1000.));
  assert_bool
    (Printf.sprintf "expected heading restored to 12.0, got %.1f" cam.heading)
    (Float.abs (wrap (cam.heading -. 12.)) <= 0.1)

let full_sweep_finds_left_waypoint_quickly _ =
  let cam, steps = fake ~bearing:(Some (-40.)) ~heading:0. in
  assert_bool "ok"
    (Result.is_ok
       (Reaim.run steps ~scan:true ~rate_deg_per_ms:rate steer ~turned:no_turn
          ~at_ms:1000.));
  assert_bool
    (Printf.sprintf "expected heading within 4 deg of -40, got %.1f" cam.heading)
    (Float.abs (wrap (cam.heading +. 40.)) <= 4.);
  assert_bool
    (Printf.sprintf "expected <= 3 total turns (2 sweep + 1 fix), got %d"
       cam.turns)
    (cam.turns <= 3)

let full_sweep_finds_behind_waypoint _ =
  let cam, steps = fake ~bearing:(Some 175.) ~heading:0. in
  assert_bool "ok"
    (Result.is_ok
       (Reaim.run steps ~scan:true ~rate_deg_per_ms:rate steer ~turned:no_turn
          ~at_ms:1000.));
  assert_bool
    (Printf.sprintf "expected heading within 4 deg of 175, got %.1f" cam.heading)
    (Float.abs (wrap (cam.heading -. 175.)) <= 4.)

(* Regression for testing-16: if a waypoint was already passed and is unseen
   around 360 deg, full_sweep must return to the starting heading rather than
   leaving the camera facing 180 deg backwards. *)
let full_sweep_restores_heading_when_unseen _ =
  let cam, steps = fake ~bearing:None ~heading:12. in
  assert_bool "ok"
    (Result.is_ok
       (Reaim.run steps ~scan:true ~rate_deg_per_ms:rate steer ~turned:no_turn
          ~at_ms:1000.));
  assert_bool
    (Printf.sprintf "expected heading restored to 12.0, got %.1f" cam.heading)
    (Float.abs (wrap (cam.heading -. 12.)) <= 0.1)

let () =
  run_test_tt_main
    ("sv keyframe re-aim"
    >::: [
           "narrow sweep recovers left mid-dodge heading"
           >:: narrow_sweep_recovers_dodge_heading;
           "narrow sweep recovers right mid-dodge heading"
           >:: narrow_sweep_recovers_right_dodge_heading;
           "narrow sweep restores heading when unseen"
           >:: narrow_sweep_restores_heading_when_unseen;
           "full sweep finds left waypoint quickly"
           >:: full_sweep_finds_left_waypoint_quickly;
           "full sweep finds waypoint behind"
           >:: full_sweep_finds_behind_waypoint;
           "full sweep restores heading when unseen"
           >:: full_sweep_restores_heading_when_unseen;
         ])
