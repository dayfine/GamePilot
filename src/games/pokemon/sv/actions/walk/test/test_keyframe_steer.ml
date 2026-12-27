(* Sv_rules.Keyframe_steer on scripted fits. *)
open OUnit2
open Matchers
module G = Sv_rules.Keyframe_gate
module S = Sv_rules.Keyframe_steer

let waypoint ?(hold = false) image ~from_ms ~until_ms a b : S.waypoint =
  {
    image;
    min_inliers = 25;
    scale = Some { low = 0.75; high = 1.25 };
    from_ms;
    until_ms;
    heading_deg = (a, b);
    tolerance_deg = 4.;
    hold_until_next = hold;
  }

(* Plan 99.56's waypoints, as 99.47-2 read them. *)
let steer : S.t =
  {
    waypoints =
      [
        waypoint "area-zero-steer-door-lawn.png" ~from_ms:600 ~until_ms:8600
          (-20.) (-20.);
        {
          (waypoint "area-zero-steer-terrace-lawn.png" ~from_ms:9600
             ~until_ms:12800 (-10.5) (-9.8))
          with
          min_inliers = 40;
          scale = Some { low = 0.95; high = 1.2 };
        };
        {
          (waypoint "area-zero-steer-slab.png" ~from_ms:13200 ~until_ms:18600
             10. 6.7)
          with
          min_inliers = 30;
          scale = Some { low = 0.8; high = 1.1 };
        };
        {
          (waypoint "area-zero-rock-spot-ref-far.png" ~from_ms:31000
             ~until_ms:40914 11. 11.)
          with
          min_inliers = 30;
          scale = Some { low = 0.85; high = 1.2 };
        };
      ];
    reaim = true;
  }

let no_turn ~from_ms:_ ~to_ms:_ = 0.

(* A fit whose yaw is [deg]. *)
let hit ?(scale = 1.) inliers deg : G.hit =
  {
    inliers;
    dx = tan (deg *. Float.pi /. 180.) *. G.focal_widths;
    dy = 0.;
    scale;
    rot = 0.;
  }

let none = hit 0 0.

let test_wanted _ =
  let w = waypoint "a.png" ~from_ms:1000 ~until_ms:3000 0. 10. in
  assert_that (S.wanted_deg w ~turned:no_turn ~at_ms:2000.) (float_equal 5.);
  assert_that (S.wanted_deg w ~turned:no_turn ~at_ms:9000.) (float_equal 10.);
  let turned ~from_ms ~to_ms = (to_ms -. from_ms) /. 100. in
  assert_that
    (S.wanted_deg w ~turned ~at_ms:4000.)
    (float_equal ~epsilon:1e-6 20.)

let test_read _ =
  let hits = [ hit 40 (-1.4); none; none; none ] in
  (match S.read steer ~reached:(-1) ~turned:no_turn ~at_ms:700. hits with
  | Some c ->
      assert_that c.waypoint (equal_to 0);
      assert_that c.off_deg (float_equal ~epsilon:0.01 18.6);
      assert_that (S.turn_deg steer c)
        (is_some_and (float_equal ~epsilon:0.01 (-18.6)))
  | None -> assert_failure "door-lawn reads");
  assert_that
    (S.read steer ~reached:(-1) ~turned:no_turn ~at_ms:9000. hits)
    is_none;
  let on = [ hit 40 (-21.); none; none; none ] in
  assert_that
    (Option.bind
       (S.read steer ~reached:(-1) ~turned:no_turn ~at_ms:700. on)
       (S.turn_deg steer))
    is_none

let test_latest_and_hold _ =
  let held =
    {
      steer with
      waypoints =
        List.map
          (fun (w : S.waypoint) -> { w with hold_until_next = true })
          steer.waypoints;
    }
  in
  let both = [ hit 40 (-30.); hit 50 (-10.) ~scale:1.05; none; none ] in
  (match S.read held ~reached:(-1) ~turned:no_turn ~at_ms:10000. both with
  | Some c -> assert_that c.waypoint (equal_to 1)
  | None -> assert_failure "terrace-lawn reads");
  let first = [ hit 40 (-30.); none; none; none ] in
  assert_bool "held past its window"
    (Option.is_some
       (S.read held ~reached:0 ~turned:no_turn ~at_ms:10000. first));
  assert_bool "not once a later one held"
    (Option.is_none
       (S.read held ~reached:1 ~turned:no_turn ~at_ms:10000. first))

let test_tap_and_probe _ =
  assert_that (S.tap_ms ~rate_deg_per_ms:0.079 18.6) (equal_to 235);
  assert_that (S.tap_ms ~rate_deg_per_ms:0.079 1.) (equal_to 40);
  assert_that (S.tap_ms ~rate_deg_per_ms:0.079 (-90.)) (equal_to 450);
  let gate : G.t =
    {
      references =
        [ { image = "n.png"; min_inliers = 40; scale = None; yaw_deg = None } ];
      frames = 2;
    }
  in
  (match S.probe_gate (Some gate) (Some steer) with
  | Some g -> assert_that (List.length g.references) (equal_to 5)
  | None -> assert_failure "a probe");
  let hits = [ hit 1 0.; hit 2 0.; hit 3 0. ] in
  assert_that (List.length (S.gate_hits (Some gate) hits)) (equal_to 1);
  assert_that (List.length (S.steer_hits (Some gate) hits)) (equal_to 2);
  assert_that (S.nearest steer ~at_ms:20000.) (equal_to 2);
  assert_bool "no waypoint refused"
    (Result.is_error (S.check { waypoints = []; reaim = true }))

let () =
  run_test_tt_main
    ("keyframe_steer"
    >::: [
           "wanted heading" >:: test_wanted;
           "read" >:: test_read;
           "latest waypoint and hold" >:: test_latest_and_hold;
           "tap and probe" >:: test_tap_and_probe;
         ])
