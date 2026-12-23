(* Sv_walk.Keyframe_reaim: after a fled battle, re-aims the camera onto the
   nearest keyframe waypoint using a centered outward sweep. The fake camera
   turns at [rate_deg_per_ms]; a waypoint at [bearing] reads when within 30
   degrees of the camera heading. *)
open OUnit2
open Matchers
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

(* When scan=false, the narrow +-45 deg sweep still recovers a waypoint
   just outside the 30 deg FOV (e.g. a camera restored mid-dodge). *)
let narrow_sweep_recovers_dodge_heading _ =
  let cam, steps = fake ~bearing:(Some 0.) ~heading:(-40.) in
  assert_that
    (Result.is_ok
       (Reaim.run steps ~scan:false ~rate_deg_per_ms:rate steer ~turned:no_turn
          ~at_ms:1000.))
    (equal_to ~printer:string_of_bool true);
  assert_that (Float.abs (wrap cam.heading)) (le (module Float_ord) 4.)

let narrow_sweep_recovers_right_dodge_heading _ =
  let cam, steps = fake ~bearing:(Some 0.) ~heading:40. in
  assert_that
    (Result.is_ok
       (Reaim.run steps ~scan:false ~rate_deg_per_ms:rate steer ~turned:no_turn
          ~at_ms:1000.))
    (equal_to ~printer:string_of_bool true);
  assert_that (Float.abs (wrap cam.heading)) (le (module Float_ord) 4.)

let narrow_sweep_restores_heading_when_unseen _ =
  let cam, steps = fake ~bearing:None ~heading:12. in
  assert_that
    (Result.is_ok
       (Reaim.run steps ~scan:false ~rate_deg_per_ms:rate steer ~turned:no_turn
          ~at_ms:1000.))
    (equal_to ~printer:string_of_bool true);
  assert_that
    (Float.abs (wrap (cam.heading -. 12.)))
    (le (module Float_ord) 0.1)

let full_sweep_finds_left_waypoint_quickly _ =
  let cam, steps = fake ~bearing:(Some (-40.)) ~heading:0. in
  assert_that
    (Result.is_ok
       (Reaim.run steps ~scan:true ~rate_deg_per_ms:rate steer ~turned:no_turn
          ~at_ms:1000.))
    (equal_to ~printer:string_of_bool true);
  assert_that (Float.abs (wrap (cam.heading +. 40.))) (le (module Float_ord) 4.);
  assert_that cam.turns (le (module Int_ord) 3)

let full_sweep_finds_behind_waypoint _ =
  let cam, steps = fake ~bearing:(Some 175.) ~heading:0. in
  assert_that
    (Result.is_ok
       (Reaim.run steps ~scan:true ~rate_deg_per_ms:rate steer ~turned:no_turn
          ~at_ms:1000.))
    (equal_to ~printer:string_of_bool true);
  assert_that
    (Float.abs (wrap (cam.heading -. 175.)))
    (le (module Float_ord) 4.)

(* If a waypoint was already passed and is unseen around 360 deg, full_sweep
   restores the starting heading instead of leaving the camera reversed. *)
let full_sweep_restores_heading_when_unseen _ =
  let cam, steps = fake ~bearing:None ~heading:12. in
  assert_that
    (Result.is_ok
       (Reaim.run steps ~scan:true ~rate_deg_per_ms:rate steer ~turned:no_turn
          ~at_ms:1000.))
    (equal_to ~printer:string_of_bool true);
  assert_that
    (Float.abs (wrap (cam.heading -. 12.)))
    (le (module Float_ord) 0.1)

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
