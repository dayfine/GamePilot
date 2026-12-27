(* The player's place on a route's plane from a camera found in a point map
   (Sv_place.Point_map_place). The numbers are made up; the wanted places follow
   this rule: the player is ahead of a camera, along its heading, by the
   distance for its tilt. The step from the map's own player to the one found,
   told in the map's axes, is turned right by the map's heading and added to the
   map's own place. The headings add up. *)
open OUnit2
open Matchers
module Place = Sv_place.Point_map_place

type pose = Sv_motion.Goal_walk.pose = { x : float; y : float; heading : float }
[@@deriving test_matcher, show]

let near = float_equal ~epsilon:1e-3
let at x y heading = match_pose ~x:(near x) ~y:(near y) ~heading:(near heading)
let stand x y heading tilt = { Place.player = { x; y; heading }; tilt }
let camera x z yaw tilt : Wire.Camera_place.camera = { x; y = 0.; z; yaw; tilt }

let test_the_maps_own_camera _ =
  assert_that
    (Place.player (stand 14. 2. 80. 14.) (camera 0. 0. 0. 14.))
    (at 14. 2. 80.)

(* A camera 40 degrees off the map's: a step turned by our heading instead of
   the map's would put the player at (12.584, 1.648), a second of running away. *)
let test_the_step_turns_with_the_maps_heading _ =
  assert_that
    (Place.player (stand 14. 2. 80. 14.) (camera 0.6 (-0.9) 40. 14.))
    (at 13.1415 0.8200 120.)

let test_a_map_that_looks_along_the_plane _ =
  assert_that
    (Place.player (stand 0. 0. 0. 14.) (camera 0.6 (-0.9) 40. 14.))
    (at 1.0130 (-1.0503) 40.)

let test_cameras_of_another_tilt _ =
  assert_that
    (Place.player (stand 5.4 3.3 84.16 9.5)
       (camera (-0.0999) 1.5338 (-31.041) 2.107))
    (at 6.7712 3.8467 53.119);
  assert_that
    (Place.player (stand 2. (-1.) (-120.) (-15.)) (camera (-0.8) 0.7 12. 40.))
    (at 1.4065 (-2.0550) (-108.))

let test_the_heading_wraps _ =
  assert_that
    (Place.player (stand (-3.) 7.5 170. 6.) (camera 1.2 0.4 25. 36.))
    (at (-4.4320) 6.6943 (-165.))

let test_the_camera_comes_nearer_as_it_looks_up _ =
  let behind tilt = Place.camera_behind ~tilt in
  assert_that (behind (-40.)) (near 0.52);
  assert_that (behind 7.) (near 0.61);
  assert_that (behind 43.) (near 0.92);
  assert_that (behind 60.) (near 0.92)

let () =
  run_test_tt_main
    ("point_map_place"
    >::: [
           "the map's own camera" >:: test_the_maps_own_camera;
           "the step turns with the map's heading"
           >:: test_the_step_turns_with_the_maps_heading;
           "a map that looks along the plane"
           >:: test_a_map_that_looks_along_the_plane;
           "cameras of another tilt" >:: test_cameras_of_another_tilt;
           "the heading wraps" >:: test_the_heading_wraps;
           "the camera comes nearer as it looks up"
           >:: test_the_camera_comes_nearer_as_it_looks_up;
         ])
