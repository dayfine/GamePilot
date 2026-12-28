(* The log line of a picture read in point maps (Sv_place.Place_log): each kind word for word. *)
open OUnit2
open Matchers
module Log = Sv_place.Place_log

let map name : Sv_place.Place_maps.map =
  { name; stand = { player = { x = 0.; y = 0.; heading = 0. }; tilt = 12. } }

let flat : Wire.Camera_place.camera =
  { x = 0.; y = 0.; z = 0.; yaw = 0.; tilt = 12. }

let hit : Wire.Camera_place.hit =
  {
    camera = flat;
    inliers = 100;
    matched = 50;
    rival = 5;
    roll = 0.;
    sd = { flat with tilt = 0. };
  }

let place : Sv_motion.Goal_walk.pose = { x = 1.; y = 2.3; heading = -4.26 }
let due = { place with y = 2. }

let says text told =
  assert_that
    (Log.line
       ~maps:[ map "m1"; map "m2" ]
       { seq = 7; t_ms = 2300.; hits = [ Some hit; None ] }
       told)
    (equal_to ~printer:Fun.id
       ("place at 2300 ms (frame 7): " ^ text
      ^ " [m1 100 points, rival 5 of 50; m2 none]"))

let test_each_kind _ =
  says "believed right 1.00 ahead 2.30 turn -4.3, 0.30 from the sticks' count"
    (Believed { place; due });
  says "unexpected right 1.00 ahead 2.30 turn -4.3, 0.30 from the sticks' count"
    (Unexpected { place; due });
  says "passed over right 1.00 ahead 2.30 turn -4.3" (Passed_over place);
  says "unread, fewer than two clear maps" (Unread Few_clear_maps);
  says "unread, the maps disagree" (Unread Maps_disagree)

let () = run_test_tt_main ("place_log" >::: [ "each kind" >:: test_each_kind ])
