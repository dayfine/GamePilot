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

open Matchers

let near x = float_equal ~epsilon:1e-6 x
let line = P.straight ~length:20.
let to_the_right = (1., 0.)
let pose x y heading : Sv_motion.Goal_walk.pose = { x; y; heading }

(* The unturned stick's way, the camera's, and the turns of new stretches. *)
let looks heading camera restarted =
  all_of
    [
      field Pose.heading (near heading);
      field Pose.camera (near camera);
      field Pose.restarted (near restarted);
    ]

let test_starts_where_told _ =
  let from = Pose.on_path ~from:(pose 1. 2. 30.) line in
  assert_that (Pose.at from) (pair (near 2.) (near 1.));
  assert_that from (looks 30. 30. 0.);
  assert_that (Pose.at (Pose.on_path line)) (pair (near 0.) (near 0.))

let test_now_at_an_estimated_place _ =
  let start = Pose.on_path line in
  let right = Pose.now_at ~stick:to_the_right start (pose 3. 4. 170.) in
  assert_that (Pose.at right) (pair (near 4.) (near 3.));
  assert_that right (looks 260. 170. 0.);
  let turned_on = Pose.now_at right (pose 3. 4. (-170.)) in
  assert_that turned_on (looks 280. (-170.) 0.);
  assert_that (Pose.player turned_on).heading (near (-170.));
  let same_way = Pose.onto turned_on ~stick:to_the_right line in
  assert_that same_way (looks (-80.) (-170.) 0.)

(* The same player: against a line across, and with a stretch to the right. *)
let test_another_line _ =
  let across = P.of_points [ (0., 0.); (0., 20.) ] in
  let start = Pose.on_path ~from:(pose 3. 4. 10.) line in
  let laid = Pose.laid start across in
  assert_that (Pose.place laid).along (near 3.);
  assert_that (P.length (Pose.path laid)) (near 20.);
  assert_that laid (looks 10. 10. 0.);
  let onto = Pose.onto start ~stick:to_the_right across in
  assert_that (Pose.place onto).along (near 3.);
  assert_that onto (looks 100. 10. 90.);
  let again = Pose.onto onto ~stick:(0., 1.) line in
  assert_that again (looks 10. 10. 0.);
  let more = Pose.onto (Pose.laid onto line) ~stick:to_the_right line in
  assert_that more (looks 100. 10. 90.);
  assert_that (Pose.onto onto ~stick:(0., 0.) line) (looks 100. 10. 90.)

let test_things_seen_along_the_stick _ =
  let right =
    Pose.now_at ~stick:to_the_right (Pose.on_path line) (pose 3. 4. 0.)
  in
  assert_that (Pose.on_plane right (2., 1.)) (pair (near 3.) (near 5.))

(* Running, or standing while the camera turns. *)
let test_moved_with_the_camera _ =
  let start = Pose.onto (Pose.on_path line) ~stick:to_the_right line in
  let turned stick =
    Pose.moved ~camera_turn:20. ~stick start ~dt_ms:1000. ~deg:0.
  in
  assert_that (turned (0., 0.)) (looks 110. 20. 90.);
  assert_that (Pose.at (turned (0., 0.))) (pair (near 0.) (near 0.));
  assert_that (turned (0., 1.)) (looks 20. 20. 90.);
  let half = 10. *. Float.pi /. 180. in
  assert_that
    (Pose.at (turned (0., 1.)))
    (pair (near (cos half)) (near (sin half)))

let () =
  run_test_tt_main
    ("walk pose"
    >::: [
           "pursuit" >:: test_pose_pursuit;
           "detour within cap" >:: test_pose_detour_within_cap;
           "starts where told" >:: test_starts_where_told;
           "now at" >:: test_now_at_an_estimated_place;
           "another line" >:: test_another_line;
           "things seen" >:: test_things_seen_along_the_stick;
           "moved with the camera" >:: test_moved_with_the_camera;
           "clamps offline drift" >:: test_pose_clamps_offline_drift;
         ])
