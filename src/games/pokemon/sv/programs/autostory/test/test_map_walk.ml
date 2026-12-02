(* Sv_autostory.Map_walk: closed-loop waypoint walking over [Stick_walk.Map_leg]
   with SV's measured walk physics (7.4 mm_px/s, arrive_within 4.0, 2
   corrections): multi-waypoint navigation with drift correction, early stop
   when a dialog/cutscene starts, unreadable minimap failure
   ([map_pin_not_read]), and off-target failure ([leg_off_target]).

   Fakes: [fake_game_steps] replaces live minimap reads, camera turns, and
   stick holds with a scripted queue of positions and a [talk_after] step
   counter, recording the compass headings turned to and hold durations sent. *)

open OUnit2
open Matchers
module Leg = Stick_walk.Map_leg
module MW = Sv_autostory.Map_walk

let pt x y : Leg.point = { x; y }

let wp ?(radius = 0.) name x y : Leg.waypoint =
  { name; pin = pt x y; stop_radius = radius }

let fake_game_steps ?(talk_after = max_int) positions =
  let queue = ref positions in
  let walks = ref [] in
  let turns = ref [] in
  let step_count = ref 0 in
  let steps : MW.game_steps =
    {
      read_position =
        (fun () ->
          match !queue with
          | [] -> Ok None
          | p :: rest ->
              queue := rest;
              Ok p);
      talk_started = (fun () -> !step_count >= talk_after);
      face =
        (fun ~heading_deg ->
          turns := heading_deg :: !turns;
          Ok ());
      walk_forward =
        (fun ~hold_ms ->
          incr step_count;
          walks := hold_ms :: !walks);
      wait_ms = (fun _ -> ());
      log = (fun _ -> ());
    }
  in
  (steps, turns, walks)

let test_two_waypoints_and_correction _ =
  (* Start (100, 100) -> wp1 (100, 70) north (0 deg, ~4054 ms).
     After first walk, drifted to (100, 78) -> correction (0 deg, ~1081 ms) -> arrives (100, 71).
     Then wp2 (130, 71) east (90 deg, ~4054 ms) -> arrives (129, 71). *)
  let steps, turns, walks =
    fake_game_steps
      [
        Some (pt 100. 100.);
        Some (pt 100. 78.);
        Some (pt 100. 71.);
        Some (pt 129. 71.);
      ]
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Walk
      [ wp "north" 100. 70.; wp "east" 130. 71. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.rev !turns) (equal_to [ 0.; 0.; 90. ]);
  assert_that (List.length !walks) (equal_to 3)

let test_talk_stops_route_early _ =
  let steps, _, walks =
    fake_game_steps ~talk_after:1 [ Some (pt 100. 100.); Some (pt 100. 70.) ]
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Walk
      [ wp "first" 100. 70.; wp "second" 140. 70. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !walks) (equal_to 1)

let test_pin_not_read_fails _ =
  let steps, _, _ = fake_game_steps [ None; None ] in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "goal" 100. 70. ] in
  assert_that res
    (is_error_and_holds
       (matching
          (fun (c : Engine_run.Failure.cause) -> Some c.code)
          (equal_to "map_pin_not_read")))

let test_off_target_after_corrections _ =
  let steps, _, walks =
    fake_game_steps
      [
        Some (pt 100. 100.);
        Some (pt 100. 95.);
        Some (pt 100. 92.);
        Some (pt 100. 90.);
      ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "goal" 100. 50. ] in
  assert_that res
    (is_error_and_holds
       (matching
          (fun (c : Engine_run.Failure.cause) -> Some c.code)
          (equal_to "leg_off_target")));
  assert_that (List.length !walks) (equal_to 3)

let () =
  run_test_tt_main
    ("Sv_autostory.Map_walk"
    >::: [
           "two waypoints with drift correction"
           >:: test_two_waypoints_and_correction;
           "talk started skips remaining route" >:: test_talk_stops_route_early;
           "unreadable minimap twice fails with map_pin_not_read"
           >:: test_pin_not_read_fails;
           "stuck after two corrections fails with leg_off_target"
           >:: test_off_target_after_corrections;
         ])
