(* Dead-reckoned poses (Sv_motion.Walk_pose) along recorded paths
   (Sv_motion.Recorded_path). *)
open OUnit2
module P = Sv_motion.Recorded_path
module Pose = Sv_motion.Walk_pose

let cmp =
  assert_equal ~printer:string_of_float ~cmp:(fun a b ->
      Float.abs (a -. b) < 1e-6)

(* Pure pursuit from a lateral offset aims back toward the line and never
   past the end point. *)
let test_pose_pursuit _ =
  let path = P.straight ~length:10. in
  let pose = Pose.on_path path in
  let moved = Pose.moved pose ~dt_ms:1000. ~deg:90. in
  let pl = Pose.place moved in
  cmp 0. pl.along;
  cmp 1. pl.across;
  let back = Pose.to_line moved in
  assert_bool "steers back toward line" (back < 0. && back > -45.);
  cmp 10. (Pose.end_gap pose)

(* Normal detours within 3 s of the path keep exact (x, y) and across. *)
let test_pose_detour_within_cap _ =
  let open Matchers in
  let near x = float_equal ~epsilon:1e-6 x in
  let path = P.straight ~length:20. in
  let right = Pose.moved (Pose.on_path path) ~dt_ms:2600. ~deg:90. in
  let pl_right = Pose.place right in
  assert_that (Pose.at right) (pair (near 0.) (near 2.6));
  assert_that pl_right.along (near 0.);
  assert_that pl_right.across (near 2.6);
  let diag = Pose.moved (Pose.on_path path) ~dt_ms:2000. ~deg:(-45.) in
  let pl_diag = Pose.place diag in
  let d = Float.sqrt 2. in
  assert_that (Pose.at diag) (pair (near d) (near (-.d)));
  assert_that pl_diag.along (near d);
  assert_that pl_diag.across (near (-.d))

(* Prolonged sideways running clamps across to +-3 s on both sides while
   preserving progress along the path, including on rotated paths. *)
let test_pose_clamps_offline_drift _ =
  let open Matchers in
  let near x = float_equal ~epsilon:1e-6 x in
  let run_steps pose ~n ~dt_ms ~deg =
    let rec loop i p =
      if i = 0 then p else loop (i - 1) (Pose.moved p ~dt_ms ~deg)
    in
    loop n pose
  in
  let path = P.straight ~length:20. in
  let right = run_steps (Pose.on_path path) ~n:10 ~dt_ms:1000. ~deg:45. in
  let pl_right = Pose.place right in
  let along_45 = 5. *. Float.sqrt 2. in
  assert_that pl_right.along (near along_45);
  assert_that pl_right.across (near 3.);
  assert_that (Pose.at right) (pair (near along_45) (near 3.));
  let left = run_steps (Pose.on_path path) ~n:10 ~dt_ms:1000. ~deg:(-45.) in
  let pl_left = Pose.place left in
  assert_that pl_left.along (near along_45);
  assert_that pl_left.across (near (-3.));
  assert_that (Pose.at left) (pair (near along_45) (near (-3.)));
  let sideways = Pose.moved (Pose.on_path path) ~dt_ms:10000. ~deg:90. in
  let pl_side = Pose.place sideways in
  assert_that pl_side.along (near 0.);
  assert_that pl_side.across (near 3.);
  let rotated = P.of_points [ (0., 0.); (0., 20.) ] in
  let rot_left = run_steps (Pose.on_path rotated) ~n:10 ~dt_ms:1000. ~deg:45. in
  let pl_rot = Pose.place rot_left in
  assert_that pl_rot.along (near along_45);
  assert_that pl_rot.across (near (-3.));
  assert_that (Pose.at rot_left) (pair (near 3.) (near along_45))

let () =
  run_test_tt_main
    ("walk pose"
    >::: [
           "pursuit" >:: test_pose_pursuit;
           "detour within cap" >:: test_pose_detour_within_cap;
           "clamps offline drift" >:: test_pose_clamps_offline_drift;
         ])
