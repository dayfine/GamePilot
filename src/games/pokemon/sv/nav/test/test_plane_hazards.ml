(* The plane's hazards in a straight's frame (Sv_nav.Plane_hazards), recorded
   paths (Sv_nav.Recorded_path), dead-reckoned poses (Sv_nav.Walk_pose), and
   goal routes (Sv_rules.Goal_route). *)
open OUnit2
module H = Sv_nav.Plane_hazards
module P = Sv_nav.Recorded_path
module Pose = Sv_nav.Walk_pose
module R = Sv_rules.Goal_route

(* A rim running north 2 s east of the start. *)
let rim : R.hazard =
  {
    id = "rim";
    kind = Drop;
    points = [ { x = 2.; y = -5. }; { x = 2.; y = 20. } ];
  }

let from = { R.x = 0.; y = 0. }

let cmp =
  assert_equal ~printer:string_of_float ~cmp:(fun a b ->
      Float.abs (a -. b) < 1e-6)

(* Facing north, the rim is 2 s to the right; facing east, 2 s ahead. *)
let test_frame _ =
  let north = H.in_frame [ rim ] ~from ~heading:0. in
  cmp 2. (H.distance north ~at:(0., 0.));
  cmp 1. (H.distance north ~at:(0., 1.));
  let east = H.in_frame [ rim ] ~from ~heading:90. in
  cmp 1. (H.distance east ~at:(1., 0.));
  cmp 2. (H.distance east ~at:(0., 5.))

(* Along the rim keeps its room; toward it, within 2 s, it does not; away it
   does. *)
let test_margin _ =
  let h = H.in_frame [ rim ] ~from ~heading:0. in
  let m deg = H.margin h ~at:(0., 0.) ~heading:deg ~horizon:2. in
  assert_bool "along" (m 0. >= 0.);
  assert_bool "toward" (m 60. < 0.);
  assert_bool "away" (m (-60.) >= 0.);
  (* Within 1 s, coming no nearer is enough. *)
  let near deg = H.margin h ~at:(0., 1.5) ~heading:deg ~horizon:2. in
  assert_bool "parallel within 1 s" (near 0. >= 0.);
  assert_bool "nearer within 1 s" (near 10. < 0.);
  (* The walk's doubt widens a drop's room. *)
  let doubt = H.in_frame ~slack:1. [ rim ] ~from ~heading:0. in
  assert_bool "toward, with doubt"
    (H.margin doubt ~at:(0., 0.) ~heading:30. ~horizon:2. < 0.)

(* A rock's outline is closed: its last edge counts. *)
let test_rock_closed _ =
  let rock : R.hazard =
    {
      id = "rock";
      kind = Rock;
      points =
        [
          { x = -1.; y = 5. };
          { x = 1.; y = 5. };
          { x = 1.; y = 7. };
          { x = -1.; y = 7. };
        ];
    }
  in
  let h = H.in_frame [ rock ] ~from ~heading:0. in
  cmp 0.5 (H.distance h ~at:(6., -1.5))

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

let test_goal_route_check _ =
  let route : R.t =
    {
      from = { x = 0.; y = 0. };
      from_heading = 0.;
      via = [ { x = 0.; y = 5. } ];
      goal = { x = -5.; y = 5. };
      within = 1.5;
      landmarks = [];
      approach = None;
      hazards = [ rim ];
    }
  in
  assert_bool "valid route" (Result.is_ok (R.check route));
  cmp 10. (R.length route)

let () =
  run_test_tt_main
    ("plane hazards"
    >::: [
           "in a straight's frame" >:: test_frame;
           "room a heading keeps" >:: test_margin;
           "a rock's outline closed" >:: test_rock_closed;
           "walk pose pursuit" >:: test_pose_pursuit;
           "goal route check" >:: test_goal_route_check;
         ])
