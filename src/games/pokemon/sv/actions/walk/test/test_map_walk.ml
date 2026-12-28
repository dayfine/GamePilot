(* Sv_walk.Map_walk: closed-loop waypoint walking over [Stick_walk.Map_leg]
   with SV's measured walk physics (7.4 mm_px/s, arrive_within 4.0, 2
   corrections): multi-waypoint navigation with drift correction, early stop
   when a dialog/cutscene starts, restarting the leg after fleeing a wild
   battle, a far misread dropped, a missed read after a hold reckoned from
   the hold, unreadable minimap failure ([map_pin_not_read]), and off-target
   failure ([leg_off_target]).

   Fakes: [fake_game_steps] replaces live minimap reads, interrupt checks,
   camera turns, and stick holds with a scripted queue of positions and
   interrupt events, recording the compass headings turned to and hold
   durations sent. [Steered] tests Steered_route's rides on a fake console. *)

open OUnit2
open Matchers
module Leg = Stick_walk.Map_leg
module MW = Sv_walk.Map_walk

let pt x y : Leg.point = { x; y }

let wp ?(radius = 0.) name x y : Leg.waypoint =
  { name; pin = pt x y; stop_radius = radius }

(* No map in the fake unless a test gives one: a map check fails. *)
let no_map ~around:_ =
  Error (Engine_run.Failure.cause "map_position_not_read" "no map in the fake")

let fake_game_steps ?(talk_after = max_int) ?(battle_after = max_int)
    ?(flee_on_step = -1) ?(always_over = false) ?(lasts = ref [])
    ?(interrupts = ref []) ?(face_fails = 0) ?(read_on_map = no_map)
    ?(held = ref []) ?(read_camera_heading = fun () -> None)
    ?(stick_degs = ref []) positions =
  let face_fails = ref face_fails in
  let battle_shown = ref false in
  let queue = ref positions in
  let walks = ref [] in
  let turns = ref [] in
  let step_count = ref 0 in
  let fled_once = ref false in
  let steps : MW.game_steps =
    {
      read_position =
        (fun ~last ->
          lasts := last :: !lasts;
          match !queue with
          | [] -> Ok None
          | p :: rest ->
              queue := rest;
              Ok p);
      check_interrupt =
        (fun () ->
          match !interrupts with
          | next :: rest ->
              interrupts := rest;
              Ok next
          | [] ->
              if always_over then Ok Sv_actions.Walk_interrupt.Battle_over
              else if !battle_shown then (
                battle_shown := false;
                Ok Sv_actions.Walk_interrupt.Battle_over)
              else if !step_count >= talk_after then
                Ok Sv_actions.Walk_interrupt.Talk_started
              else if !step_count >= battle_after then
                Ok Sv_actions.Walk_interrupt.Battle_started
              else if !step_count = flee_on_step && not !fled_once then (
                fled_once := true;
                Ok Sv_actions.Walk_interrupt.Battle_over)
              else Ok Sv_actions.Walk_interrupt.Continue);
      read_camera_heading;
      face =
        (fun ~heading_deg ->
          turns := heading_deg :: !turns;
          if !face_fails > 0 then (
            decr face_fails;
            battle_shown := true;
            Error (Engine_run.Failure.cause "direction_unread" "no N"))
          else Ok ());
      walk_forward =
        (fun ~stick_deg ~hold_ms ->
          incr step_count;
          stick_degs := stick_deg :: !stick_degs;
          walks := hold_ms :: !walks;
          match !held with
          | ms :: rest ->
              held := rest;
              min ms hold_ms
          | [] -> hold_ms);
      read_on_map;
      wait_ms = (fun _ -> ());
      log = (fun _ -> ());
    }
  in
  (steps, turns, walks)

let test_two_waypoints_and_correction _ =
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

let test_battle_stops_route_early _ =
  let steps, _, walks =
    fake_game_steps ~battle_after:1 [ Some (pt 100. 100.); Some (pt 100. 70.) ]
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Ride
      [ wp "first" 100. 70.; wp "second" 140. 70. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !walks) (equal_to 1)

let test_flee_restarts_leg _ =
  (* Interrupted on step 1 at (100, 88), flees, restarts leg (fresh corrections)
     and arrives after 2 more walks -> would have failed Off_target without
     restarting the leg budget if a third walk were needed. *)
  let steps, _, walks =
    fake_game_steps ~flee_on_step:1
      [
        Some (pt 100. 100.);
        Some (pt 100. 88.);
        Some (pt 100. 78.);
        Some (pt 100. 71.);
      ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "goal" 100. 70. ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !walks) (equal_to 3)

(* The battle began as the hold did: the player is where it started. *)
let test_battle_with_no_plausible_read_goes_on_from_before _ =
  let lasts = ref [] in
  let steps, _, walks =
    fake_game_steps ~flee_on_step:1 ~lasts ~held:(ref [ 0 ])
      [
        Some (pt 100. 100.);
        Some (pt 300. 300.);
        Some (pt 500. 300.);
        Some (pt 300. 500.);
        Some (pt 500. 500.);
        Some (pt 100. 71.);
      ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "goal" 100. 70. ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !walks) (equal_to 2);
  assert_that (List.hd !lasts) (equal_to (Some (pt 100. 100.)))

(* A ride with dash_from_px 60: [sent] records each hold as "dash" or "ride". *)
let dashing steps sent : MW.game_steps =
  let record kind ~stick_deg ~hold_ms =
    sent := kind :: !sent;
    steps.MW.walk_forward ~stick_deg ~hold_ms
  in
  {
    steps with
    walk_forward =
      Sv_walk.Long_dash.dash_long_moves ~from_px:60. ~ride:(record "ride")
        ~dash:(record "dash") ~log:ignore;
  }

(* 200 px north dashes; a battle stops it 50 px in (2.5 s of the dash, which
   counts as the ride's ms for 50 px, so dead reckoning agrees with the read)
   and the resumed 150 px dashes again (a hold let go drops the dash, so each
   hold clicks anew); the next waypoint, 40 px east, rides. A dash's hold
   covers its distance at dash speed: 150 px at 20 px/s is 7.5 s. *)
let test_long_moves_dash _ =
  let sent = ref [] in
  let steps, _, walks =
    fake_game_steps ~flee_on_step:1 ~held:(ref [ 2_500 ])
      [
        Some (pt 100. 300.);
        Some (pt 100. 250.);
        Some (pt 100. 101.);
        Some (pt 140. 100.);
      ]
  in
  let res =
    MW.walk_route (dashing steps sent) ~name:"test" ~by:Ride
      [ wp "north" 100. 100.; wp "east" 140. 100. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.rev !sent)
    (equal_to ~printer:(String.concat ",") [ "dash"; "dash"; "ride" ]);
  assert_that (List.rev !walks)
    (equal_to
       ~printer:(fun l -> String.concat "," (List.map string_of_int l))
       [ 10_000; 7_500; 3_008 ])

(* A dash cut 50 px in by a battle counts as the ride's 50 px (3759 ms at
   13.3 px/s); a whole dash counts its whole ride hold. *)
let test_cut_dash_counts_ride_ms _ =
  let ridden ~dashed =
    Sv_walk.Long_dash.dash_long_moves ~from_px:60.
      ~ride:(fun ~stick_deg:_ ~hold_ms -> hold_ms)
      ~dash:(fun ~stick_deg:_ ~hold_ms -> min dashed hold_ms)
      ~log:ignore ~stick_deg:0. ~hold_ms:15_038
  in
  assert_that (ridden ~dashed:2_500) (equal_to ~printer:string_of_int 3_759);
  assert_that (ridden ~dashed:max_int) (equal_to ~printer:string_of_int 15_038)

let test_pin_not_read_fails _ =
  let steps, _, _ = fake_game_steps [ None; None ] in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "goal" 100. 70. ] in
  assert_that res
    (is_error_and_holds
       (matching
          (fun (c : Engine_run.Failure.cause) -> Some c.code)
          (equal_to "map_pin_not_read")))

let test_off_target_after_corrections _ =
  (* The first hold goes 15 px of 50: off its end, read again, and the map
     check finds the player where the minimap did. *)
  let steps, _, walks =
    fake_game_steps
      ~read_on_map:(fun ~around:_ -> Ok (pt 100. 85.))
      [
        Some (pt 100. 100.);
        Some (pt 100. 85.);
        Some (pt 100. 85.);
        Some (pt 100. 75.);
        Some (pt 100. 68.);
      ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "goal" 100. 50. ] in
  assert_that res
    (is_error_and_holds
       (matching
          (fun (c : Engine_run.Failure.cause) -> Some c.code)
          (equal_to "leg_off_target")));
  (* Each hold goes over a quarter of its length: no sidestep. *)
  assert_that (List.length !walks) (equal_to 3)

(* A hold that went 2 px of 45 steps aside 50 degrees left, then corrects. *)
let test_stuck_hold_steps_aside _ =
  let steps, turns, walks =
    fake_game_steps
      [
        Some (pt 100. 100.);
        Some (pt 100. 98.);
        Some (pt 95. 96.);
        Some (pt 100. 55.);
      ]
  in
  let _ =
    MW.walk_route steps ~name:"test" ~by:Walk [ wp ~radius:6. "goal" 100. 55. ]
  in
  assert_that (List.nth (List.rev !turns) 1) (equal_to 310.);
  assert_that (List.nth (List.rev !walks) 1) (equal_to Sv_walk.Sidestep.hold_ms)

(* A ride pressed on a ledge: every read the same spot, sidesteps going
   nowhere. The stall watch fails the leg before its corrections run out. *)
let test_pressed_on_a_wall_fails_as_stalled _ =
  let steps, _, _ =
    fake_game_steps (List.init 40 (fun _ -> Some (pt 100. 100.)))
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Ride [ wp ~radius:5. "goal" 100. 40. ]
  in
  assert_that res
    (is_error_and_holds
       (matching
          (fun (c : Engine_run.Failure.cause) -> Some c.code)
          (equal_to "leg_stalled")))

let test_stall_watch_resets_on_a_new_best _ =
  let module SW = Sv_walk.Stall_watch in
  let w = SW.create () in
  let note (d, h) =
    match SW.note w ~distance_px:d ~hold_ms:h with
    | SW.Moving -> "moving"
    | SW.Stalled _ -> "stalled"
  in
  (* List.map runs in order; a list literal of calls would not. *)
  let seq =
    List.map note
      [ (50., 1000); (49., 3000); (40., 3000); (39., 3000); (39., 3000) ]
  in
  assert_that seq
    (equal_to [ "moving"; "moving"; "moving"; "moving"; "stalled" ])

let test_moving_hold_does_not_step_aside _ =
  let steps, _, walks =
    fake_game_steps
      [ Some (pt 100. 100.); Some (pt 100. 60.); Some (pt 100. 55.) ]
  in
  let _ =
    MW.walk_route steps ~name:"test" ~by:Walk [ wp ~radius:6. "goal" 100. 55. ]
  in
  assert_that (List.mem Sv_walk.Sidestep.hold_ms !walks) (equal_to false)

let test_ride_uses_faster_physics _ =
  let walk_steps, _, walk_holds =
    fake_game_steps [ Some (pt 100. 100.); Some (pt 100. 40.) ]
  in
  let ride_steps, _, ride_holds =
    fake_game_steps [ Some (pt 100. 100.); Some (pt 100. 40.) ]
  in
  let target = [ wp "north" 100. 40. ] in
  assert_that
    (MW.walk_route walk_steps ~name:"w" ~by:Walk target)
    (is_ok_and_holds (equal_to ()));
  assert_that
    (MW.walk_route ride_steps ~name:"r" ~by:Ride target)
    (is_ok_and_holds (equal_to ()));
  match (!walk_holds, !ride_holds) with
  | [ w_ms ], [ r_ms ] -> assert_bool "ride hold shorter than walk" (r_ms < w_ms)
  | _ -> assert_failure "expected one hold each"

let test_misread_far_away_is_dropped _ =
  let steps, turns, walks =
    fake_game_steps
      [
        Some (pt 100. 100.);
        Some (pt 900. 900.);
        Some (pt 300. 700.);
        Some (pt 900. 300.);
        Some (pt 600. 900.);
        Some (pt 100. 71.);
        Some (pt 100. 71.);
      ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "goal" 100. 70. ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.rev !turns) (equal_to [ 0. ]);
  assert_that (List.length !walks) (equal_to 1)

(* 07.01: after a wild battle at the hold's start a far spot read twice, with
   no map to check it, is not taken; the walk goes on from before the battle. *)
let test_far_read_that_repeats_is_not_taken _ =
  let steps, turns, walks =
    fake_game_steps ~flee_on_step:1 ~held:(ref [ 0 ])
      [
        Some (pt 100. 100.);
        Some (pt 300. 300.);
        Some (pt 303. 298.);
        Some (pt 100. 71.);
      ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "goal" 100. 70. ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.rev !turns) (equal_to [ 0.; 0. ]);
  assert_that (List.length !walks) (equal_to 2)

let test_estimates_carry_over_waypoints _ =
  let steps, _, walks =
    fake_game_steps [ Some (pt 100. 100.); None; None; None; None; None ]
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Walk
      [ wp "first" 100. 90.; wp "second" 100. 80.; wp "third" 100. 70. ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to "map_pin_not_read"));
  assert_that (List.length !walks) (equal_to 3)

let test_missed_read_reckons_hold _ =
  let steps, _, walks =
    fake_game_steps
      [
        Some (pt 100. 100.);
        None;
        Some (pt 100. 71.);
        Some (pt 100. 71.);
        Some (pt 130. 70.);
      ]
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Walk
      [ wp "north" 100. 70.; wp "east" 130. 70. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !walks) (equal_to 2)

let test_arrival_on_estimate_reads_near_it _ =
  let lasts = ref [] in
  let steps, _, _ =
    fake_game_steps ~lasts
      [ Some (pt 100. 100.); None; Some (pt 100. 71.); Some (pt 100. 70.5) ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "north" 100. 70. ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  let near_estimate (p : Leg.point) = Float.abs (p.y -. 70.) < 4. in
  assert_that
    (Option.map near_estimate (Option.join (List.nth_opt !lasts 0)))
    (equal_to (Some true))

let test_far_first_read_is_read_again_near_the_waypoint _ =
  let lasts = ref [] in
  let steps, _, walks =
    fake_game_steps ~lasts
      [ Some (pt 1937. 496.); Some (pt 100. 100.); Some (pt 100. 71.) ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "north" 100. 70. ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.rev !lasts)
    (equal_to [ None; Some (pt 100. 70.); Some (pt 100. 100.) ]);
  assert_that (List.length !walks) (equal_to 1)

let test_far_first_read_fails_at_the_plan_start _ =
  let steps, _, walks =
    fake_game_steps [ Some (pt 539. 892.); Some (pt 539. 892.) ]
  in
  let res =
    MW.walk_route ~start:(pt 100. 100.) steps ~name:"test" ~by:Walk
      [ wp "north" 100. 70. ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to "off_start"));
  assert_that (List.length !walks) (equal_to 0)

let test_unread_start_fails _ =
  let steps, _, walks = fake_game_steps [ None; None; None; None ] in
  let res =
    MW.walk_route ~start:(pt 100. 100.) steps ~name:"test" ~by:Walk
      [ wp "north" 100. 70. ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to "off_start"));
  assert_that (List.length !walks) (equal_to 0)

let test_one_misread_at_the_start_is_skipped _ =
  let lasts = ref [] in
  let steps, _, walks =
    fake_game_steps ~lasts
      [
        Some (pt 539. 892.);
        Some (pt 101. 100.);
        Some (pt 101. 101.);
        Some (pt 100. 71.);
      ]
  in
  let res =
    MW.walk_route ~start:(pt 100. 100.) steps ~name:"test" ~by:Walk
      [ wp "north" 100. 70. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !walks) (equal_to 1)

(* A walk north from a stated start; the reads made before its first hold
   are counted in [reads_before_hold]. *)
let walk_from_start ?start_unread ~reads_before_hold positions =
  let lasts = ref [] in
  let steps, turns, walks = fake_game_steps ~lasts positions in
  let walk_forward ~stick_deg ~hold_ms =
    if !walks = [] then reads_before_hold := List.length !lasts;
    steps.walk_forward ~stick_deg ~hold_ms
  in
  let res =
    MW.walk_route ~start:(pt 100. 100.) ?start_unread
      { steps with walk_forward }
      ~name:"test" ~by:Walk
      [ wp "north" 100. 70. ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  (res, List.rev !turns, List.rev !walks)

(* A start where nothing reads (icons over the minimap): no read before the
   first hold, which is aimed and sized from the stated start as a read start's
   is. *)
let test_unread_start_is_taken_as_given _ =
  let read_reads = ref (-1) and unread_reads = ref (-1) in
  let res, turns, holds =
    walk_from_start ~reads_before_hold:read_reads
      [ Some (pt 100. 100.); Some (pt 100. 100.); Some (pt 100. 71.) ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that !read_reads (equal_to 2);
  let res, unread_turns, unread_holds =
    walk_from_start ~start_unread:true ~reads_before_hold:unread_reads
      [ Some (pt 100. 71.) ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that !unread_reads (equal_to 0);
  assert_that unread_turns (equal_to turns);
  assert_that unread_holds (equal_to holds);
  assert_that (List.length holds) (equal_to 1)

(* Reads that fail a read start [off_start] are never made at an unread one. *)
let test_unread_start_skips_reads_that_would_fail _ =
  let far = Some (pt 539. 892.) in
  let reads = ref (-1) in
  let res, _, holds =
    walk_from_start ~start_unread:false ~reads_before_hold:reads [ far; far ]
  in
  assert_that res (is_error_and_holds (equal_to "off_start"));
  assert_that (List.length holds) (equal_to 0);
  let res, _, holds =
    walk_from_start ~start_unread:true ~reads_before_hold:reads
      [ Some (pt 100. 71.); far; far ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that !reads (equal_to 0);
  assert_that (List.length holds) (equal_to 1)

let test_unmeasured_method_fails _ =
  let steps, _, _ = fake_game_steps [] in
  let res = MW.walk_route steps ~name:"test" ~by:Glide [ wp "goal" 100. 70. ] in
  assert_that res
    (is_error_and_holds
       (matching
          (fun (c : Engine_run.Failure.cause) -> Some c.code)
          (equal_to "bad_args")))

(* A wild battle began during the camera turn; the battle is
   fought (check_interrupt), then the turn is made again. *)
let turn_into_battle () =
  let steps, turns, walks =
    fake_game_steps ~face_fails:1 [ Some (pt 100. 100.); Some (pt 100. 71.) ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "north" 100. 70. ] in
  (res, List.rev !turns, !walks)

let test_turn_into_battle_walks_on _ =
  let res, _, _ = turn_into_battle () in
  assert_that res (is_ok_and_holds (equal_to ()))

let test_turn_into_battle_turns_again _ =
  let _, turns, _ = turn_into_battle () in
  assert_that turns (equal_to [ 0.; 0. ])

let test_turn_failing_again_fails _ =
  let steps, _, _ =
    fake_game_steps ~face_fails:2 [ Some (pt 100. 100.); Some (pt 100. 71.) ]
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Walk [ wp "north" 100. 70. ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to "direction_unread"))

(* An interrupt every time the leg walks on: the waypoint fails. *)
let test_endless_interrupts_fail _ =
  let steps, _, _ =
    fake_game_steps ~always_over:true
      (List.init 20 (fun _ -> Some (pt 100. 100.)))
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Walk [ wp "north" 100. 70. ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to "leg_interrupted"))

(* Five battles at each of two waypoints: ten in the walk, over the cap, but
   five per waypoint, so each stays under it. *)
let test_each_waypoint_counts_its_own_interrupts _ =
  let over5 = List.init 5 (fun _ -> Sv_actions.Walk_interrupt.Battle_over) in
  let interrupts =
    ref
      (over5
      @ [
          Sv_actions.Walk_interrupt.Continue;
          Sv_actions.Walk_interrupt.Continue;
          Sv_actions.Walk_interrupt.Continue;
        ]
      @ over5)
  in
  let steps, _, _ =
    fake_game_steps ~interrupts
      (List.init 6 (fun _ -> Some (pt 100. 100.))
      @ List.init 6 (fun _ -> Some (pt 100. 71.))
      @ [ Some (pt 100. 41.) ])
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Walk
      [ wp "north" 100. 70.; wp "further" 100. 40. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()))

(* Seven battles on one leg (a strong wild one met again and again): the
   waypoint is still reached. *)
let test_seven_interrupts_on_one_leg_walk_on _ =
  let interrupts =
    ref (List.init 7 (fun _ -> Sv_actions.Walk_interrupt.Battle_over))
  in
  let steps, _, _ =
    fake_game_steps ~interrupts
      (List.init 8 (fun _ -> Some (pt 100. 100.)) @ [ Some (pt 100. 71.) ])
  in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "north" 100. 70. ] in
  assert_that res (is_ok_and_holds (equal_to ()))

(* Records the map checks and answers each with [answer]. *)
let map_reads answer =
  let calls = ref [] in
  let read_on_map ~around =
    calls := around :: !calls;
    answer
  in
  (calls, read_on_map)

(* 12.02 (south_province_six): the minimap's Pokémon icons made reads agree
   35-66 px off the plan's start while the player stood on it; one map check
   near the start settles it. *)
let start_reads_off = [ Some (pt 140. 100.); Some (pt 140. 100.) ]

let walk_from_start ~read_on_map reads =
  let steps, _, walks = fake_game_steps ~read_on_map reads in
  let res =
    MW.walk_route ~start:(pt 100. 100.) steps ~name:"test" ~by:Walk
      [ wp "north" 100. 70. ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  (res, walks)

let test_map_check_confirms_the_start _ =
  let calls, read_on_map = map_reads (Ok (pt 101. 100.)) in
  let res, walks =
    walk_from_start ~read_on_map (start_reads_off @ [ Some (pt 100. 71.) ])
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !walks) (equal_to 1);
  assert_that !calls (equal_to [ (pt 100. 100., 60.) ])

let test_map_check_elsewhere_fails_off_start _ =
  let calls, read_on_map = map_reads (Ok (pt 140. 100.)) in
  let res, walks = walk_from_start ~read_on_map start_reads_off in
  assert_that res (is_error_and_holds (equal_to "off_start"));
  assert_that (List.length !walks) (equal_to 0);
  assert_that (List.length !calls) (equal_to 1)

let test_failed_map_check_fails_off_start _ =
  let calls, read_on_map =
    map_reads
      (Error (Engine_run.Failure.cause "map_position_not_read" "no pin"))
  in
  let res, walks = walk_from_start ~read_on_map start_reads_off in
  assert_that res (is_error_and_holds (equal_to "off_start"));
  assert_that (List.length !walks) (equal_to 0);
  assert_that (List.length !calls) (equal_to 1)

let bridge_start = pt 662. 791.
let bridge_end = wp "bridge_end" 830. 795.

(* A ride east over a bridge (168 px, 12635 ms) reads 118 px off the hold's
   end and off the leg, and again near the end: the map check is asked near
   the end and its read is where the player is. *)
let test_read_off_the_hold_is_checked_on_the_map _ =
  let lasts = ref [] in
  let calls, read_on_map = map_reads (Ok (pt 828. 796.)) in
  let steps, _, walks =
    fake_game_steps ~lasts ~read_on_map
      [ Some bridge_start; Some (pt 736. 867.); Some (pt 736. 867.) ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Ride [ bridge_end ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !walks) (equal_to 1);
  match !calls with
  | [ ((c : Leg.point), _) ] ->
      assert_bool "map checked near the hold's end"
        (Float.hypot (c.x -. 830.) (c.y -. 795.) < 2.);
      assert_bool "read again near the hold's end"
        (match !lasts with
        | Some (p : Leg.point) :: _ ->
            Float.hypot (p.x -. c.x) (p.y -. c.y) < 1.
        | _ -> false)
  | _ -> assert_failure "expected one map check"

(* 07.01 (Asado Desert): after a wild battle the minimap misread a spot 122
   px off twice in a row; the map check reads where the player is, between
   the walk's last read and the repeated one. *)
let test_repeated_jump_is_checked_on_the_map _ =
  let calls, read_on_map = map_reads (Ok (pt 100. 71.)) in
  let steps, _, walks =
    fake_game_steps ~read_on_map
      [ Some (pt 100. 100.); Some (pt 300. 300.); Some (pt 303. 298.) ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "goal" 100. 70. ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !walks) (equal_to 1);
  match !calls with
  | (c, r) :: _ ->
      let reaches (p : Leg.point) =
        Float.abs (p.x -. c.x) <= r && Float.abs (p.y -. c.y) <= r
      in
      assert_bool "the map check reaches both reads"
        (reaches (pt 100. 70.) && reaches (pt 303. 298.))
  | [] -> assert_failure "expected a map check"

(* 07.02 (Porto Marinada): a confident whole-map first read 419 px from the
   first waypoint was right; the map check confirms it, and the walk heads
   from there rather than from a later read near the waypoint. *)
let test_far_first_read_is_checked_on_the_map _ =
  let lasts = ref [] in
  let calls, read_on_map = map_reads (Ok (pt 400. 71.)) in
  let steps, turns, _ =
    fake_game_steps ~lasts ~read_on_map
      [ Some (pt 401. 70.); Some (pt 100. 71.) ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Ride [ wp "west" 100. 71. ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !calls) (equal_to 1);
  assert_that (List.rev !turns) (equal_to [ 270. ]);
  assert_that (List.rev !lasts) (equal_to [ None; Some (pt 400. 71.) ])

let contains_sub ~needle hay =
  let n = String.length needle and h = String.length hay in
  let rec at i =
    if i + n > h then false
    else if String.sub hay i n = needle then true
    else at (i + 1)
  in
  at 0

let test_far_first_read_fallback_log_names_retry _ =
  let logs = ref [] in
  let steps, _, _ =
    fake_game_steps
      [
        Some (pt 1937. 496.);
        Some (pt 1937. 496.);
        Some (pt 100. 100.);
        Some (pt 100. 71.);
      ]
  in
  let steps = { steps with log = (fun s -> logs := s :: !logs) } in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "north" 100. 70. ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  let map_checks =
    List.filter (contains_sub ~needle:"checking on the map") !logs
  in
  assert_that (List.length map_checks) (equal_to 1);
  assert_bool "fallback retry logged"
    (List.exists (contains_sub ~needle:"reading again near north") !logs)

let face_script results =
  let left = ref results in
  fun ~heading_deg:_ ->
    match !left with
    | r :: rest ->
        left := rest;
        r
    | [] -> Ok ()

let dir_unread = Error (Engine_run.Failure.cause "direction_unread" "no N")

let test_direction_unread_keeps_close_previous_heading _ =
  (* From (98.2, 80) to (100, 70) is ~10 deg, within 15 deg of north (0 deg). *)
  let steps, _, walks =
    fake_game_steps
      [ Some (pt 100. 100.); Some (pt 98.2 80.); Some (pt 100. 71.) ]
  in
  let steps = { steps with face = face_script [ Ok (); dir_unread ] } in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "north" 100. 70. ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !walks) (equal_to 2)

let test_direction_unread_fails_on_large_turn _ =
  let steps, _, walks =
    fake_game_steps
      [ Some (pt 100. 100.); Some (pt 100. 71.); Some (pt 130. 71.) ]
  in
  let steps = { steps with face = face_script [ Ok (); dir_unread ] } in
  let res =
    MW.walk_route steps ~name:"test" ~by:Walk
      [ wp "north" 100. 70.; wp "east" 130. 71. ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to "direction_unread"));
  assert_that (List.length !walks) (equal_to 1)

let test_direction_unread_fails_after_battle _ =
  let steps, _, walks =
    fake_game_steps ~flee_on_step:1
      [ Some (pt 100. 100.); Some (pt 100. 85.); Some (pt 100. 71.) ]
  in
  let steps = { steps with face = face_script [ Ok (); dir_unread ] } in
  let res =
    MW.walk_route steps ~name:"test" ~by:Walk [ wp "north" 100. 70. ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to "direction_unread"));
  assert_that (List.length !walks) (equal_to 1)

let test_direction_unread_measures_gap_from_last_real_turn _ =
  (* First turn faces 0 deg. Second wants ~10 deg (kept at 0 deg). Third
     wants ~20 deg (10 deg from second, 20 deg from real 0 deg) -> fails. *)
  let steps, _, walks =
    fake_game_steps
      [ Some (pt 100. 100.); Some (pt 98.2 80.); Some (pt 96.4 80.) ]
  in
  let steps =
    { steps with face = face_script [ Ok (); dir_unread; dir_unread ] }
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Walk [ wp "north" 100. 70. ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to "direction_unread"));
  assert_that (List.length !walks) (equal_to 2)

let test_read_on_the_hold_opens_no_map _ =
  let calls, read_on_map = map_reads (Ok (pt 0. 0.)) in
  let steps, _, _ =
    fake_game_steps ~read_on_map [ Some bridge_start; Some (pt 826. 794.) ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Ride [ bridge_end ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !calls) (equal_to 0)

let test_second_read_on_the_hold_opens_no_map _ =
  let calls, read_on_map = map_reads (Ok (pt 0. 0.)) in
  let steps, _, _ =
    fake_game_steps ~read_on_map
      [ Some bridge_start; Some (pt 736. 867.); Some (pt 827. 797.) ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Ride [ bridge_end ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !calls) (equal_to 0)

(* A failed map check goes on from the hold's end, as an estimate: the
   arrival there stands once two reads near it agree. *)
let test_failed_map_check_goes_on_from_the_estimate _ =
  let lasts = ref [] in
  let calls, read_on_map =
    map_reads (Error (Engine_run.Failure.cause "map_failed" "no map"))
  in
  let steps, _, walks =
    fake_game_steps ~lasts ~read_on_map
      [
        Some bridge_start;
        Some (pt 736. 867.);
        Some (pt 736. 867.);
        Some (pt 829. 795.);
        Some (pt 829. 796.);
      ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Ride [ bridge_end ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !calls) (equal_to 1);
  assert_that (List.length !walks) (equal_to 1);
  assert_that (List.length !lasts) (equal_to 5)

(* The same walk with no read after the estimate: it is not taken as an
   arrival at the walk's end (console A, 05.17 on Violet, 2026-12-09). *)
let test_unconfirmed_estimate_at_the_end_fails _ =
  let _, read_on_map =
    map_reads (Error (Engine_run.Failure.cause "map_failed" "no map"))
  in
  let steps, _, _ =
    fake_game_steps ~read_on_map
      [ Some bridge_start; Some (pt 736. 867.); Some (pt 736. 867.) ]
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Ride [ bridge_end ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to "arrival_not_confirmed"))

(* Answers the map checks in turn; past [answers], no map. *)
let map_answers answers =
  let left = ref answers in
  let calls = ref 0 in
  let read_on_map ~around =
    incr calls;
    match !left with
    | a :: rest ->
        left := rest;
        a
    | [] -> no_map ~around
  in
  (calls, read_on_map)

(* Console A, 05.17 on Violet (2026-12-09): the player stood at (660, 199),
   114 px east of the chase start, and the walk declared arrival on the
   dead-reckoned (546, 204). Two reads that agree away from the pin, read on
   the map too, walk on from there, west to the start. *)
let test_estimate_contradicted_by_two_reads_walks_on _ =
  let far = pt 660. 199. in
  let calls, read_on_map = map_answers [ Ok far ] in
  let steps, turns, walks =
    fake_game_steps ~read_on_map
      [
        Some (pt 540. 200.);
        Some (pt 540. 200.);
        None;
        Some far;
        Some far;
        Some (pt 546. 204.5);
      ]
  in
  let res =
    MW.walk_route ~start:(pt 540. 200.) steps ~name:"to_start" ~by:Walk
      [ wp ~radius:3. "start" 546. 204. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that !calls (equal_to 1);
  assert_that (List.length !walks) (equal_to 2);
  assert_that (List.nth_opt !turns 0)
    (is_some_and (float_equal ~epsilon:2. 267.5))

(* Console A, 08.05 on Violet at dusk (2026-12-10): a ride to Medali's
   street_b read nothing after the hold, then the minimap read a false spot
   98 px off the estimate twice. The map check decides where the player is. *)
let street_b = wp "street_b" 2110. 562.
let dusk_reads = [ Some (pt 2075. 588.); None; Some (pt 2045. 489.) ]
let dusk_reads = dusk_reads @ [ Some (pt 2045. 489.) ]

let test_far_reads_off_an_estimate_read_on_the_map _ =
  let calls, read_on_map = map_answers [ Ok (pt 2111. 563.) ] in
  let steps, _, walks = fake_game_steps ~read_on_map dusk_reads in
  let res = MW.walk_route steps ~name:"test" ~by:Ride [ street_b ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that !calls (equal_to 1);
  assert_that (List.length !walks) (equal_to 1)

(* With no map read the two reads are not taken: no ride back from the false
   spot; the estimate stays unconfirmed, and the walk's end fails. *)
let test_far_reads_off_an_estimate_with_no_map_are_not_taken _ =
  let steps, turns, walks = fake_game_steps dusk_reads in
  let res =
    MW.walk_route steps ~name:"test" ~by:Ride [ street_b ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to "arrival_not_confirmed"));
  assert_that (List.length !turns) (equal_to 1);
  assert_that (List.length !walks) (equal_to 1)

(* Console A, 08.05 on Violet (2026-12-10): by Medali's Gym a signboard
   stopped the ride to the junction at (2125, 556), 15 px short, with no
   minimap read after each hold; the reads put the player at the same spot
   every time, and the walk rode into the sign 8 times. A restart no closer
   to the pin than the last one now steps aside first. *)
let junction = wp ~radius:4. "junction" 2138. 547.
let sign = Some (pt 2125. 556.)
let pinned = [ None; sign; sign ]

let test_restart_in_place_steps_aside _ =
  let at_pin = Some (pt 2138. 547.) in
  let steps, _, walks =
    fake_game_steps
      ([ Some (pt 2108. 564.) ] @ pinned @ pinned @ [ None; at_pin; at_pin ])
  in
  let res = MW.walk_route steps ~name:"test" ~by:Ride [ junction ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.mem Sv_walk.Sidestep.hold_ms !walks) (equal_to true)

(* Restarts that each begin closer to the pin are progress: no side step. *)
let test_restart_that_progresses_does_not_step_aside _ =
  let at_pin = Some (pt 2138. 547.) in
  let nearer = Some (pt 2132. 545.) in
  let steps, _, walks =
    fake_game_steps
      ([ Some (pt 2108. 564.) ]
      @ pinned
      @ [ None; nearer; nearer; None; at_pin; at_pin ])
  in
  let res = MW.walk_route steps ~name:"test" ~by:Ride [ junction ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.mem Sv_walk.Sidestep.hold_ms !walks) (equal_to false)

(* Restarts that each begin a few px closer to the pin (under agree_px from
   the last) still progress: no side step. *)
let test_restart_that_creeps_does_not_step_aside _ =
  let at_pin = Some (pt 2138. 547.) in
  let creep_1 = Some (pt 2129. 553.) in
  let creep_2 = Some (pt 2133. 550.) in
  let steps, _, walks =
    fake_game_steps
      ([ Some (pt 2108. 564.) ]
      @ pinned
      @ [ None; creep_1; creep_1; None; creep_2; creep_2; None; at_pin; at_pin ]
      )
  in
  let res = MW.walk_route steps ~name:"test" ~by:Ride [ junction ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.mem Sv_walk.Sidestep.hold_ms !walks) (equal_to false)

(* Console A, 08.05 on Violet (2026-12-10): by Medali's Gym the quest marker
   and the party icons cover the minimap's centre, so after the junction no
   read came at all and the ride ended on an estimate short of the door mat.
   With no two reads agreeing, the map check reads between the estimate and
   the pin. *)
let gym_door_mat = wp "gym_door_mat" 2152. 542.

let test_unread_arrival_is_read_on_the_map _ =
  let calls, read_on_map = map_reads (Ok (pt 2151. 543.)) in
  let steps, _, walks = fake_game_steps ~read_on_map [ Some (pt 2138. 547.) ] in
  let res = MW.walk_route steps ~name:"test" ~by:Ride [ gym_door_mat ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !calls) (equal_to 1);
  assert_that (List.length !walks) (equal_to 1)

(* The map does not read either: the estimate stays unconfirmed, and the
   walk's end fails as before. *)
let test_unread_arrival_with_no_map_stays_unconfirmed _ =
  let calls, read_on_map =
    map_reads (Error (Engine_run.Failure.cause "map_failed" "no map"))
  in
  let steps, _, walks = fake_game_steps ~read_on_map [ Some (pt 2138. 547.) ] in
  let res =
    MW.walk_route steps ~name:"test" ~by:Ride [ gym_door_mat ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to "arrival_not_confirmed"));
  assert_that (List.length !calls) (equal_to 1);
  assert_that (List.length !walks) (equal_to 1)

let test_map_that_does_not_close_fails _ =
  let _, read_on_map =
    map_reads (Error (Engine_run.Failure.cause "overworld_failed" "stuck"))
  in
  let steps, _, _ =
    fake_game_steps ~read_on_map
      [ Some bridge_start; Some (pt 736. 867.); Some (pt 736. 867.) ]
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Ride [ bridge_end ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)
  in
  assert_that res (is_error_and_holds (equal_to "overworld_failed"))

let test_reckon_tolerance _ =
  assert_that
    (Sv_walk.Walk_reads.reckon_tolerance_px ~hold_px:168.)
    (equal_to 58.8);
  assert_that
    (Sv_walk.Walk_reads.reckon_tolerance_px ~hold_px:30.)
    (equal_to 25.)

(* Scarlet 09.06 at night (2026-12-10): ice_02, a 9703 ms ride east, met wild
   battles part way; the minimap read nothing after the first, and a spot 63
   px south-west of the start after the second. Here the battle cuts the
   hold 3000 ms in: the ride got 40 px east, to [ice_ridden]. *)
let ice_start = pt 823. 353.
let ice_02 = wp "ice_02" 952. 357.
let ice_ridden = pt 862.9 354.2
let ice_misread = pt 783. 402.

let near (a : Leg.point) (b : Leg.point) =
  Float.hypot (a.x -. b.x) (a.y -. b.y) < 1.

let ice_ride ?(read_on_map = no_map) ?(held = [ 3000 ]) ~interrupts ~lasts reads
    =
  let steps, turns, walks =
    fake_game_steps ~lasts ~read_on_map ~held:(ref held)
      ~interrupts:(ref interrupts) (Some ice_start :: reads)
  in
  let res = MW.walk_route steps ~name:"test" ~by:Ride [ ice_02 ] in
  (res, List.rev !turns, List.rev !walks, List.rev !lasts)

let battle_in_first_hold =
  [ Sv_actions.Walk_interrupt.Continue; Sv_actions.Walk_interrupt.Battle_over ]

(* No read after the battle: the walk goes on from where the 3000 ms ridden
   took the player, not from the leg's start. *)
let test_battle_mid_ride_goes_on_from_the_ridden_part _ =
  let lasts = ref [] in
  let res, _, _, lasts =
    ice_ride ~interrupts:battle_in_first_hold ~lasts
      [ None; Some (pt 903. 356.); Some (pt 952. 357.) ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  match List.nth lasts 2 with
  | Some p -> assert_bool "read near the ridden part" (near p ice_ridden)
  | None -> assert_failure "expected a read after the resumed hold"

(* From that estimate the 6700 ms left are not held blind: 3 s, then a read. *)
let test_hold_from_an_estimate_is_capped _ =
  let lasts = ref [] in
  let _, _, walks, _ =
    ice_ride ~interrupts:battle_in_first_hold ~lasts
      [ None; Some (pt 903. 356.); Some (pt 952. 357.) ]
  in
  assert_that
    (List.filteri (fun i _ -> i < 2) walks)
    (equal_to [ 9703; MW.estimate_hold_ms ])

(* The read after the battle 93 px off where the ride went, and again near
   it, is checked on the map, around the ridden part; the walk goes on from
   the map's read, never from the misread. *)
let test_read_off_the_ride_after_a_battle_is_checked_on_the_map _ =
  let lasts = ref [] in
  let calls, read_on_map = map_reads (Ok (pt 861. 355.)) in
  let res, turns, _, _ =
    ice_ride ~read_on_map ~interrupts:battle_in_first_hold ~lasts
      [ Some ice_misread; Some ice_misread; Some (pt 952. 357.) ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  (match !calls with
  | [ (c, _) ] ->
      assert_bool "map checked near the ridden part" (near c ice_ridden)
  | _ -> assert_failure "expected one map check");
  assert_bool "no walk heads off south of east"
    (List.for_all (fun h -> h > 85. && h < 95.) turns)

(* The log's sequence: a battle 3000 ms in with no read after it, then one
   2000 ms into the capped hold from the estimate, with the misread twice
   and no map. The walk goes on east from estimates, never at 75 deg from
   the misread, and reaches ice_02. *)
let test_ice_02_battles_replayed _ =
  let lasts = ref [] in
  let res, turns, walks, _ =
    ice_ride ~held:[ 3000; 2000 ]
      ~interrupts:
        (battle_in_first_hold
        @ [
            Sv_actions.Walk_interrupt.Continue;
            Sv_actions.Walk_interrupt.Battle_over;
          ])
      ~lasts
      [
        None;
        Some ice_misread;
        Some ice_misread;
        Some (pt 929. 356.);
        Some (pt 952. 357.);
      ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_bool "every walk heads east"
    (List.for_all (fun h -> h > 85. && h < 95.) turns);
  assert_that
    (List.filteri (fun i _ -> i < 3) walks)
    (equal_to [ 9703; MW.estimate_hold_ms; MW.estimate_hold_ms ])

(* A 200 px walk from an estimate: two capped holds, then reads. They spend
   none of the leg's corrections, so the full hold and one correction after
   them still arrive (counted, the third walk's read would be Off_target). *)
let test_capped_holds_keep_the_correction_budget _ =
  let steps, _, walks =
    fake_game_steps ~held:(ref [ 1000 ])
      ~interrupts:
        (ref
           [
             Sv_actions.Walk_interrupt.Continue;
             Sv_actions.Walk_interrupt.Battle_over;
           ])
      [
        Some (pt 100. 300.);
        None;
        None;
        Some (pt 100. 250.);
        Some (pt 100. 112.);
        Some (pt 100. 100.5);
      ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "goal" 100. 100. ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that
    (List.filteri (fun i _ -> i >= 1 && i <= 2) (List.rev !walks))
    (equal_to [ MW.estimate_hold_ms; MW.estimate_hold_ms ])

(* A battle met before a walk (no hold since the read): a far read after it
   is checked as a hold's end is, and the walk goes on from where it was. *)
let test_battle_before_a_walk_checks_the_read _ =
  let steps, turns, _ =
    fake_game_steps
      ~interrupts:(ref [ Sv_actions.Walk_interrupt.Battle_over ])
      [
        Some (pt 100. 100.);
        Some (pt 300. 300.);
        Some (pt 500. 300.);
        Some (pt 300. 500.);
        Some (pt 500. 500.);
        Some (pt 100. 71.);
      ]
  in
  let res = MW.walk_route steps ~name:"test" ~by:Walk [ wp "goal" 100. 70. ] in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.rev !turns) (equal_to [ 0. ])

(* Scarlet 09.09 testing-1 (2026-12-10), dogleg_north: a battle came at the
   end of a 4486 ms ride from (1502, 674) at 140 deg that had stalled near
   (1507, 693). After it the minimap read (1555, 675), 50 px east of the
   player, then (1554, 703), near the hold's dead-reckoned end. Off the ride's
   line, the first read is checked on the map, which reads the player at
   (1505, 684); the walk heads from there down the leg, not back west at 198
   deg or 219 deg from a misread. *)
let test_09_09_jump_after_a_battle_is_checked_on_the_map _ =
  let calls, read_on_map = map_reads (Ok (pt 1505. 684.)) in
  let steps, turns, _ =
    fake_game_steps ~read_on_map
      ~interrupts:
        (ref
           [
             Sv_actions.Walk_interrupt.Continue;
             Sv_actions.Walk_interrupt.Battle_over;
           ])
      [
        Some (pt 1502. 674.);
        Some (pt 1555. 675.);
        Some (pt 1554. 703.);
        Some (pt 1540. 720.);
      ]
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Ride [ wp "dogleg_north" 1540. 720. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  (match !calls with
  | [ (c, _) ] ->
      assert_bool "map checked at the ride's end"
        (Float.hypot (c.x -. 1540.) (c.y -. 720.) < 2.)
  | _ -> assert_failure "expected one map check");
  match List.rev !turns with
  | _ :: second :: _ ->
      assert_bool "the second walk heads down the leg"
        (Float.abs (second -. Leg.bearing (pt 1505. 684.) (pt 1540. 720.)) < 1.)
  | _ -> assert_failure "expected two walks"

(* A battle 3000 ms into a 200 px ride north; the map check confirms the
   player 30 px east of the leg's line. The walk rides back onto the line 15 px
   ahead of its nearest point, (100, 247), then on north; never straight to
   the waypoint across the off-road ground. *)
let test_walk_rejoins_the_leg_line_after_a_battle _ =
  let _, read_on_map = map_reads (Ok (pt 130. 262.)) in
  let steps, turns, _ =
    fake_game_steps ~read_on_map ~held:(ref [ 3000 ])
      ~interrupts:
        (ref
           [
             Sv_actions.Walk_interrupt.Continue;
             Sv_actions.Walk_interrupt.Battle_over;
           ])
      [
        Some (pt 100. 300.);
        Some (pt 130. 262.);
        Some (pt 100. 247.);
        Some (pt 100. 100.);
      ]
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Ride [ wp "north" 100. 100. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that
    (List.map Float.round (List.rev !turns))
    (equal_to
       ~printer:(fun l -> String.concat "," (List.map string_of_float l))
       [ 0.; Float.round (Leg.bearing (pt 130. 262.) (pt 100. 247.)); 0. ])

let test_leg_line_rejoin _ =
  let line = (pt 100. 300., pt 100. 100.) in
  let rejoin p = Sv_walk.Leg_line.rejoin line p in
  assert_that (rejoin (pt 105. 200.)) (equal_to None);
  assert_that (rejoin (pt 130. 108.)) (equal_to None);
  assert_that (rejoin (pt 130. 262.)) (equal_to (Some (pt 100. 247.)))

(* A confirm waypoint (09.09's ramp_entry, at a cliff's foot) reached on an
   estimate, with no map and no reads: the walk fails there, never going on. *)
let test_confirm_waypoint_on_estimates_fails _ =
  let steps, _, _ = fake_game_steps [ Some (pt 100. 100.) ] in
  let res =
    MW.walk_route ~confirm:[ "ramp" ] steps ~name:"test" ~by:Walk
      [ wp "ramp" 100. 90. ]
  in
  assert_that res
    (is_error_and_holds
       (matching
          (fun (c : Engine_run.Failure.cause) -> Some c.code)
          (equal_to "waypoint_unconfirmed")))

(* The minimap says arrived; the map check puts the player 7 px short, so the
   walk corrects north from the map's read, and the next check confirms. *)
let test_confirm_waypoint_corrects_from_the_map _ =
  let answers = ref [ pt 100. 97.; pt 100. 90.2 ] in
  let calls = ref 0 in
  let read_on_map ~around:_ =
    incr calls;
    match !answers with
    | p :: rest ->
        answers := rest;
        Ok p
    | [] -> no_map ~around:(pt 0. 0., 0.)
  in
  let steps, turns, _ =
    fake_game_steps ~read_on_map
      [ Some (pt 100. 100.); Some (pt 100. 90.5); Some (pt 100. 90.) ]
  in
  let res =
    MW.walk_route ~confirm:[ "ramp" ] steps ~name:"test" ~by:Walk
      [ wp "ramp" 100. 90. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that !calls (equal_to 2);
  assert_that (List.hd !turns) (equal_to 0.)

(* The walk arrives on a read, and two more minimap reads agree inside the
   radius: the confirm waypoint stands without opening the map. *)
let test_confirm_waypoint_on_agreeing_minimap_opens_no_map _ =
  let calls, read_on_map = map_reads (Ok (pt 100. 90.)) in
  let steps, _, _ =
    fake_game_steps ~read_on_map
      [
        Some (pt 100. 100.);
        Some (pt 100. 90.5);
        Some (pt 100. 90.2);
        Some (pt 100. 90.1);
      ]
  in
  let res =
    MW.walk_route ~confirm:[ "ramp" ] steps ~name:"test" ~by:Walk
      [ wp "ramp" 100. 90. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !calls) (equal_to 0)

(* Two agreeing minimap reads outside the radius go to the map. *)
let test_confirm_waypoint_minimap_off_the_pin_opens_the_map _ =
  let calls, read_on_map = map_reads (Ok (pt 100. 90.)) in
  let steps, _, _ =
    fake_game_steps ~read_on_map
      [
        Some (pt 100. 100.);
        Some (pt 100. 90.5);
        Some (pt 120. 90.);
        Some (pt 120. 90.);
      ]
  in
  let res =
    MW.walk_route ~confirm:[ "ramp" ] steps ~name:"test" ~by:Walk
      [ wp "ramp" 100. 90. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !calls) (equal_to 1)

(* 09.09 run 7: after a battle the minimap jumped to one far spot twice, and
   the map check read the player 30 px off the ride; that read is where the
   walk goes on from, not checked on the map a second time. *)
let test_map_read_after_a_battle_is_not_checked_again _ =
  let calls, read_on_map = map_reads (Ok (pt 130. 262.)) in
  let steps, _, _ =
    fake_game_steps ~read_on_map ~held:(ref [ 3000 ])
      ~interrupts:
        (ref
           [
             Sv_actions.Walk_interrupt.Continue;
             Sv_actions.Walk_interrupt.Battle_over;
           ])
      [
        Some (pt 100. 300.);
        Some (pt 300. 300.);
        Some (pt 300. 300.);
        Some (pt 100. 247.);
        Some (pt 100. 100.);
      ]
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Ride [ wp "north" 100. 100. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.length !calls) (equal_to 1)

(* A 200 px ride into a confirm waypoint holds at most 2000 ms, then reads. *)
let test_hold_into_a_confirm_waypoint_is_capped _ =
  let steps, _, walks = fake_game_steps [ Some (pt 100. 300.) ] in
  ignore
    (MW.walk_route ~confirm:[ "ramp" ] steps ~name:"test" ~by:Ride
       [ wp "ramp" 100. 100. ]);
  assert_that (List.rev !walks)
    (matching
       (function first :: _ -> Some first | [] -> None)
       (equal_to Sv_walk.Confirm_arrival.hold_ms))

(* A plan's confirm waypoints on one spot, each standing on one map check: a
   walk that would open the map more than its budget fails on the next, and
   logs how many it took. *)
let confirm_walk n =
  let calls, read_on_map = map_reads (Ok (pt 100. 100.)) in
  let steps, _, _ = fake_game_steps ~read_on_map [ Some (pt 100. 100.) ] in
  let lines = ref [] in
  let steps = { steps with log = (fun l -> lines := l :: !lines) } in
  let spot i : Sv_rules.Walk_args.waypoint =
    {
      name = Printf.sprintf "spot_%d" i;
      pin = { x = 100.; y = 100. };
      stop_radius = 0.;
      confirm = true;
      steady = false;
      aim = false;
    }
  in
  let res =
    Sv_walk.Plan_route.walk steps ~name:"test" ~by:Ride (List.init n spot)
  in
  (res, List.length !calls, List.hd !lines)

let test_map_checks_within_the_budget_pass _ =
  let res, calls, last = confirm_walk Sv_walk.Map_check_budget.per_walk in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that calls (equal_to Sv_walk.Map_check_budget.per_walk);
  assert_that last (equal_to "SV test: map checks: 40 of 40.")

let test_map_check_past_the_budget_fails _ =
  let res, calls, last = confirm_walk (Sv_walk.Map_check_budget.per_walk + 5) in
  assert_that res
    (is_error_and_holds
       (matching
          (fun (c : Engine_run.Failure.cause) -> Some (c.code, c.repeats))
          (equal_to ("map_check_budget", true))));
  assert_that calls (equal_to Sv_walk.Map_check_budget.per_walk);
  assert_that last (equal_to "SV test: map checks: 40 of 40.")

(* Sv_walk.Steered_route and Steer_ride on a fake console: a player that
   rides along the camera's heading while the left stick is held (dashing at
   Map_walk.dash_physics' speed with the stick clicked, else at the ride's),
   a camera the right stick turns at [rate] degrees per ms of full tilt
   (0.083, as measured on the console), N reads that show the camera
   [north_lag_ms] late (450 ms, as on the console), and exact minimap reads
   unless a test bends them. *)
module Steered = struct
  module SR = Sv_walk.Steer_ride

  module Float_order = struct
    type t = float

    let compare = Float.compare
    let show = string_of_float
  end

  module Int_order = struct
    type t = int

    let compare = Int.compare
    let show = string_of_int
  end

  type console = {
    mutable at : Leg.point;
    mutable heading : float;
    mutable clock : float;
    mutable queued : (float * Wire.command) list;  (** start, press *)
    mutable queue_end : float;
    mutable releases : int;
    mutable faces : int;
    mutable holds : int;
    mutable wrong_reads : Leg.point list;
    mutable battle_at : float option;
    mutable in_battle : bool;
    mutable trail : Leg.point list;
    mutable cooldowns : int list;
    mutable tilts : float list;  (** each queued chunk's right stick *)
    mutable reads : int;
    bend : int -> Leg.point -> Leg.point;  (** read [n]'s position as read *)
    battle_leaves_at : Leg.point option;
        (** where a battle leaves the player *)
    mutable trail_at_battle : int;
    mutable battle_in_turn : bool;
        (** the next camera turn starts a wild battle: its N goes *)
    rate : float;
    north_lag_ms : float;  (** how old the camera an N read shows is *)
    mutable norths : int;
    north_jitter : int -> float;  (** degrees added to N read [n] *)
    mutable headings : float list;  (** the camera's, each 10 ms of a ride *)
    wall : Leg.point -> bool;  (** where the player cannot go *)
  }

  let console ?(heading = 90.) ?battle_at ?battle_leaves_at
      ?(battle_in_turn = false) ?(wrong_reads = []) ?(bend = fun _ p -> p)
      ?(north_jitter = fun _ -> 0.) ?(wall = fun _ -> false) at =
    {
      at;
      heading;
      clock = 0.;
      queued = [];
      queue_end = 0.;
      releases = 0;
      faces = 0;
      holds = 0;
      wrong_reads;
      battle_at;
      in_battle = false;
      trail = [ at ];
      cooldowns = [];
      tilts = [];
      reads = 0;
      bend;
      battle_leaves_at;
      trail_at_battle = 0;
      battle_in_turn;
      rate = 0.083;
      north_lag_ms = 450.;
      norths = 0;
      north_jitter;
      headings = [];
      wall;
    }

  let rad deg = deg *. Float.pi /. 180.
  let step_ms = 10.

  (* A move into the wall leaves the player where it was. [stick] is the left
     stick's angle off the camera's heading, radians. *)
  let move ?(stick = 0.) c ~speed ms =
    let d = speed *. ms /. 1000. in
    let a = rad c.heading +. stick in
    let next : Leg.point =
      { x = c.at.x +. (d *. Float.sin a); y = c.at.y -. (d *. Float.cos a) }
    in
    if not (c.wall next) then c.at <- next

  (* One 10 ms step of a held press. *)
  let press_step c (cmd : Wire.command) =
    match cmd with
    | Press { left_stick = Some left; right_stick; buttons; _ } ->
        let lx, ly = (left :> float * float) in
        let rx =
          match right_stick with
          | Some s -> fst (s :> float * float)
          | None -> 0.
        in
        c.heading <- c.heading +. (rx *. c.rate *. step_ms);
        c.headings <- c.heading :: c.headings;
        let physics =
          if List.mem Wire.LStick buttons then Sv_walk.Map_walk.dash_physics
          else Sv_walk.Map_walk.ride_physics
        in
        move c ~stick:(Float.atan2 lx ly) ~speed:physics.speed step_ms
    | _ -> ()

  let duration (cmd : Wire.command) =
    match cmd with
    | Press { hold_ms; cooldown_ms; _ } -> float_of_int (hold_ms + cooldown_ms)
    | Wait { wait_ms } -> float_of_int wait_ms

  let battle_due c =
    match c.battle_at with Some t -> c.clock >= t | None -> false

  let rec advance c t =
    if c.clock < t && not c.in_battle then (
      (match
         List.find_opt
           (fun (s, cmd) -> s <= c.clock && c.clock < s +. duration cmd)
           c.queued
       with
      | Some (_, cmd) -> press_step c cmd
      | None -> ());
      c.clock <- c.clock +. step_ms;
      c.trail <- c.at :: c.trail;
      if battle_due c then (
        c.in_battle <- true;
        c.battle_at <- None;
        c.queued <- [];
        c.queue_end <- c.clock);
      advance c t)
    else c.clock <- Float.max c.clock t

  let queue c cs =
    List.iter
      (fun cmd ->
        (match cmd with
        | Wire.Press { cooldown_ms; right_stick; _ } ->
            c.cooldowns <- cooldown_ms :: c.cooldowns;
            Option.iter
              (fun (s : Wire.stick) ->
                c.tilts <- fst (s :> float * float) :: c.tilts)
              right_stick
        | Wait _ -> ());
        let start = Float.max c.clock c.queue_end in
        c.queued <- c.queued @ [ (start, cmd) ];
        c.queue_end <- start +. duration cmd)
      cs

  let read c =
    c.reads <- c.reads + 1;
    match c.wrong_reads with
    | p :: rest ->
        c.wrong_reads <- rest;
        Some p
    | [] -> Some (c.bend c.reads c.at)

  let north_angle heading =
    let n = Float.rem (360. -. heading) 360. in
    rad (if n < 0. then n +. 360. else n)

  let ride_steps c : SR.game_steps =
    {
      queue = queue c;
      wait_until = (fun t -> advance c t);
      submit =
        (fun cs ->
          advance c c.queue_end;
          c.releases <- c.releases + 1;
          c.queued <- [];
          c.clock <-
            c.clock +. List.fold_left (fun a cmd -> a +. duration cmd) 0. cs);
      read_position = (fun ~last:_ -> Ok (read c));
      read_north =
        (fun () ->
          if c.in_battle then None
          else (
            c.norths <- c.norths + 1;
            let lag = int_of_float (c.north_lag_ms /. step_ms) in
            let shown =
              Option.value ~default:c.heading (List.nth_opt c.headings lag)
            in
            Some (north_angle (shown +. c.north_jitter c.norths))));
      overworld = (fun () -> not c.in_battle);
      now = (fun () -> c.clock);
      log = ignore;
    }

  let map_steps ?(no_north = false) c : Sv_walk.Map_walk.game_steps =
    {
      read_position = (fun ~last:_ -> Ok (read c));
      check_interrupt =
        (fun () ->
          if c.in_battle then (
            c.in_battle <- false;
            c.clock <- c.clock +. 20_000.;
            Option.iter (fun p -> c.at <- p) c.battle_leaves_at;
            c.trail_at_battle <- List.length c.trail;
            Ok Sv_actions.Walk_interrupt.Battle_over)
          else Ok Continue);
      read_camera_heading =
        (fun () ->
          if no_north || c.in_battle then None
          else Some (Float.rem c.heading 360.));
      face =
        (fun ~heading_deg ->
          c.faces <- c.faces + 1;
          c.clock <- c.clock +. 1000.;
          if c.battle_in_turn then (
            c.battle_in_turn <- false;
            c.in_battle <- true;
            Error (Engine_run.Failure.cause "direction_unread" "no N"))
          else (
            c.heading <- heading_deg;
            Ok ()));
      walk_forward =
        (fun ~stick_deg ~hold_ms ->
          c.holds <- c.holds + 1;
          move ~stick:(rad stick_deg) c
            ~speed:Sv_walk.Map_walk.ride_physics.speed (float_of_int hold_ms);
          c.clock <- c.clock +. float_of_int hold_ms;
          hold_ms);
      read_on_map = (fun ~around:_ -> Ok c.at);
      wait_ms = (fun ms -> c.clock <- c.clock +. float_of_int ms);
      log = ignore;
    }

  let waypoint i (x, y) : Leg.waypoint =
    { name = Printf.sprintf "road_%02d" i; pin = { x; y }; stop_radius = 8. }

  (* Ten points east, 60 px apart, the road bending 10 px up and down. *)
  let road =
    List.init 10 (fun i ->
        waypoint i
          (float_of_int ((i + 1) * 60), if i mod 2 = 0 then 10. else -10.))

  let walk ?(dash_from_px = Some 100.) c waypoints =
    Sv_walk.Steered_route.walk_route (map_steps c)
      { steps = ride_steps c; dash_from_px }
      ~name:"test" ~by:Ride waypoints

  let distance (a : Leg.point) (b : Leg.point) =
    Float.hypot (a.x -. b.x) (a.y -. b.y)

  (* A ride from a stated [start]: the walk's own reads made before the ride
     moves (the rider's steering reads are not counted), and its result. *)
  let ride_from_start ?start_unread c waypoints =
    let reads_at_rest = ref 0 in
    let map = map_steps c in
    let start = c.at in
    let read_position ~last =
      if c.at = start then incr reads_at_rest;
      map.read_position ~last
    in
    let res =
      Sv_walk.Steered_route.walk_route ~start ?start_unread
        { map with read_position }
        { steps = ride_steps c; dash_from_px = None }
        ~name:"test" ~by:Ride waypoints
    in
    (res, !reads_at_rest)

  let last_pin points =
    (List.nth points (List.length points - 1) : Leg.waypoint).pin

  let near_end c points =
    assert_that (distance c.at (last_pin points)) (le (module Float_order) 8.)

  let test_ten_points_one_release _ =
    let c = console { x = 0.; y = 0. } in
    assert_that (walk c road) (is_ok_and_holds (equal_to ()));
    assert_that c.releases (equal_to 1);
    assert_that c.faces (equal_to 0);
    assert_that c.holds (equal_to 0);
    near_end c road

  let test_start_is_read_before_a_ride _ =
    let c = console { x = 0.; y = 0. } in
    let res, reads_at_rest = ride_from_start c road in
    assert_that res (is_ok_and_holds (equal_to ()));
    assert_that reads_at_rest (equal_to 2);
    near_end c road

  let test_unread_start_is_not_read_before_a_ride _ =
    let c = console { x = 0.; y = 0. } in
    let res, reads_at_rest = ride_from_start ~start_unread:true c road in
    assert_that res (is_ok_and_holds (equal_to ()));
    assert_that reads_at_rest (equal_to 0);
    assert_that c.releases (equal_to 1);
    near_end c road

  let slow_px_per_s = 10.

  (* The map walk's steps on a mount whose holds cover [slow_px_per_s], slower
     than a ride's usual speed, and the holds asked of it, latest first. *)
  let slow_mount_steps c =
    let steps = map_steps c in
    let asked = ref [] in
    let walk_forward ~stick_deg ~hold_ms =
      asked := hold_ms :: !asked;
      let usual = Sv_walk.Map_walk.ride_physics.speed in
      let moved_ms = float_of_int hold_ms *. slow_px_per_s /. usual in
      ignore
        (steps.walk_forward ~stick_deg ~hold_ms:(int_of_float moved_ms) : int);
      hold_ms
    in
    ({ steps with walk_forward }, asked)

  let walk_at_slow_speed ?aim c steps route =
    Sv_walk.Steered_route.walk_route ~ride_speed:slow_px_per_s ?aim steps
      { steps = ride_steps c; dash_from_px = None }
      ~name:"test" ~by:Ride route

  let holds_text holds = String.concat "," (List.map string_of_int holds)
  let slow_route = [ { (waypoint 0 (100., 0.)) with name = "ridge" } ]

  (* With the slow mount's 10 px/s stated as the route's ride_speed, an aim
     point 100 px away is one 10 s hold, which ends at its pin. *)
  let test_ride_speed_sizes_an_aim_hold _ =
    let c = console { x = 0.; y = 0. } in
    let steps, asked = slow_mount_steps c in
    assert_that
      (walk_at_slow_speed ~aim:[ "ridge" ] c steps slow_route)
      (is_ok_and_holds (equal_to ()));
    assert_that (List.rev !asked) (equal_to ~printer:holds_text [ 10_000 ]);
    near_end c slow_route

  (* The same route with no first read, so the walk to its point is a held
     one (Map_walk), not steered: that hold too is sized at the stated speed,
     one 10 s hold for the 100 px, where the usual speed's 7.5 s would stop
     25 px short. *)
  let test_ride_speed_sizes_a_held_walk _ =
    let c = console { x = 0.; y = 0. } in
    let steps, asked = slow_mount_steps c in
    let reads = ref 0 in
    let read_position ~last =
      incr reads;
      if !reads = 1 then Ok None else steps.read_position ~last
    in
    assert_that
      (walk_at_slow_speed c { steps with read_position } slow_route)
      (is_ok_and_holds (equal_to ()));
    assert_that (List.rev !asked) (equal_to ~printer:holds_text [ 10_000 ]);
    near_end c slow_route

  (* A held walk to the route's last point whose hold no minimap read follows:
     only read 2 (the held walk's start) reads; the map check answers
     [on_map]. *)
  let held_walk_on_an_estimate ~on_map =
    let c = console { x = 0.; y = 0. } in
    let steps = map_steps c in
    let reads = ref 0 in
    let read_position ~last =
      incr reads;
      if !reads = 2 then steps.read_position ~last else Ok None
    in
    Sv_walk.Steered_route.walk_route
      { steps with read_position; read_on_map = (fun ~around:_ -> on_map c) }
      { steps = ride_steps c; dash_from_px = None }
      ~name:"test" ~by:Ride
      [ waypoint 0 (100., 0.) ]
    |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.code)

  (* Console A, 99.82 (2026-12-14): a ride to its one point "trainer" ended on
     an estimate no read nor the map check confirmed, and passed, ~60 px from
     the trainer. The route's end keeps the held walk's estimate: it fails. *)
  let test_last_point_unconfirmed_fails _ =
    let no_map _ = Error (Engine_run.Failure.cause "map_failed" "no map") in
    assert_that
      (held_walk_on_an_estimate ~on_map:no_map)
      (is_error_and_holds (equal_to "arrival_not_confirmed"))

  (* The same walk with the map check reading the player at the point. *)
  let test_last_point_confirmed_on_the_map_passes _ =
    assert_that
      (held_walk_on_an_estimate ~on_map:(fun c -> Ok c.at))
      (is_ok_and_holds (equal_to ()))

  let test_stick_held_between_chunks _ =
    let c = console { x = 0.; y = 0. } in
    assert_that (walk c road) (is_ok_and_holds (equal_to ()));
    assert_that c.cooldowns (each (equal_to 0))

  (* A 600 px dash takes at most 1.5 times the ideal: 600 px at the dash's 20
   px/s, 30 s. *)
  let test_long_dash_pace _ =
    let points = [ waypoint 0 (600., 0.) ] in
    let c = console { x = 0.; y = 0. } in
    assert_that (walk c points) (is_ok_and_holds (equal_to ()));
    let ideal = 600. /. Sv_walk.Map_walk.dash_physics.speed *. 1000. in
    assert_that c.clock (le (module Float_order) (1.5 *. ideal));
    assert_that c.releases (equal_to 1);
    near_end c points

  let max_off_road c =
    List.fold_left
      (fun m (p : Leg.point) -> Float.max m (Float.abs p.y))
      0. c.trail

  (* The camera 20 deg off the road: it turns while riding, no stop to face. *)
  let test_heading_converges_while_riding _ =
    let c = console ~heading:110. { x = 0.; y = 0. } in
    assert_that (walk c road) (is_ok_and_holds (equal_to ()));
    assert_that c.faces (equal_to 0);
    assert_that c.releases (equal_to 1);
    assert_that (max_off_road c) (le (module Float_order) 30.);
    near_end c road

  (* A wild battle 8 s in: one release for it, the ride goes on from the road
   without a turn and without riding back to a point it passed. *)
  let test_battle_goes_on_without_riding_back _ =
    let c = console ~battle_at:8000. { x = 0.; y = 0. } in
    assert_that (walk c road) (is_ok_and_holds (equal_to ()));
    assert_that c.releases (equal_to 2);
    assert_that c.faces (equal_to 0);
    let xs = List.rev_map (fun (p : Leg.point) -> p.x) c.trail in
    let rec never_back best = function
      | x :: rest -> x >= best -. 2. && never_back (Float.max best x) rest
      | [] -> true
    in
    assert_that (never_back 0. xs) (equal_to true);
    near_end c road

  (* Three reads in a row 70 px off the road (the minimap's icons): the
   ride keeps its heading, stops, reads and goes on; it never leaves the
   road. *)
  let test_wrong_reads_do_not_steer _ =
    let off =
      List.init 3 (fun i ->
          ({ x = 100. +. (5. *. float_of_int i); y = 70. } : Leg.point))
    in
    let c = console { x = 0.; y = 0. } in
    let steps = ride_steps c in
    (* Two good reads first, then the wrong ones. *)
    let reads = ref 0 in
    let steps =
      {
        steps with
        read_position =
          (fun ~last ->
            incr reads;
            if !reads > 2 && c.wrong_reads = [] && !reads < 6 then
              c.wrong_reads <- off;
            steps.read_position ~last);
      }
    in
    let res =
      Sv_walk.Steered_route.walk_route (map_steps c)
        { steps; dash_from_px = None }
        ~name:"test" ~by:Ride road
    in
    assert_that res (is_ok_and_holds (equal_to ()));
    assert_that (max_off_road c) (le (module Float_order) 15.);
    assert_that c.releases (ge (module Int_order) 2);
    near_end c road

  (* A hairpin: east to (200, 0), north to (200, 40), back west. A battle 3 s
   in leaves the player on the way back, at (120, 40), with (100, 0) and
   (200, 0) not yet passed: the ride resumes on the nearest segment, west,
   not toward the points the battle skipped. *)
  let hairpin =
    [
      waypoint 0 (100., 0.);
      waypoint 1 (200., 0.);
      waypoint 2 (200., 40.);
      waypoint 3 (100., 40.);
      waypoint 4 (0., 40.);
    ]

  let test_battle_resumes_from_nearest_segment _ =
    let c =
      console ~battle_at:3000. ~battle_leaves_at:{ x = 120.; y = 40. }
        { x = 0.; y = 0. }
    in
    assert_that (walk c hairpin) (is_ok_and_holds (equal_to ()));
    let after =
      List.filteri
        (fun i _ -> i < List.length c.trail - c.trail_at_battle)
        c.trail
    in
    assert_that
      (List.map (fun (p : Leg.point) -> p.x) after)
      (each (le (module Float_order) 122.));
    near_end c hairpin

  (* A straight road, the camera on it: one read 10 px off it (trusted, but not
   where the ride had the player) turns nothing; only two agreeing reads in a
   row steer. *)
  let test_one_offset_read_does_not_steer _ =
    let straight =
      List.init 5 (fun i -> waypoint i (float_of_int ((i + 1) * 120), 0.))
    in
    let bend n (p : Leg.point) : Leg.point =
      if n = 6 then { p with y = 10. } else p
    in
    let c = console ~bend { x = 0.; y = 0. } in
    assert_that (walk c straight) (is_ok_and_holds (equal_to ()));
    assert_that c.tilts (each (equal_to 0.));
    assert_that c.releases (equal_to 1)

  (* How far [p] lies off the route: [from], then the points. *)
  let off_route (from : Leg.point) points (p : Leg.point) =
    let pins = from :: List.map (fun (w : Leg.waypoint) -> w.pin) points in
    let rec go best = function
      | a :: (b :: _ as rest) ->
          go (Float.min best (Sv_walk.Leg_line.distance (a, b) p)) rest
      | _ -> best
    in
    go Float.infinity pins

  let max_off_route c from points =
    List.fold_left (fun m p -> Float.max m (off_route from points p)) 0. c.trail

  (* A road from (0, 0) east, [seg_px] a point, turning by the turns' degrees
     at each point. *)
  let winding ~seg_px turns =
    let _, _, pts =
      List.fold_left
        (fun ((p : Leg.point), h, acc) turn ->
          let h = h +. turn in
          let q : Leg.point =
            {
              x = p.x +. (seg_px *. Float.sin (rad h));
              y = p.y -. (seg_px *. Float.cos (rad h));
            }
          in
          (q, h, q :: acc))
        ({ x = 0.; y = 0. }, 90., [])
        turns
    in
    List.mapi (fun i (p : Leg.point) -> waypoint i (p.x, p.y)) (List.rev pts)

  (* N reads off by up to 9 degrees, as Radar_north's box middle reads a
     turning N. *)
  let n_jitter n =
    let table = [| 0.; 7.; -4.; 9.; -8.; 3.; -6.; 8.; -2.; 5.; -9.; 4. |] in
    table.(n mod Array.length table)

  (* A winding road: 30 degree bends every 20 px, right twice, left four
     times, right four times... Jittering N reads keep the ride within 5 px of
     it. *)
  let winding_road =
    let b = 30. in
    winding ~seg_px:20.
      [ 0.; b; b; -.b; -.b; -.b; -.b; b; b; b; b; -.b; -.b; -.b; -.b; b; b; 0. ]

  let origin : Leg.point = { x = 0.; y = 0. }

  let test_jittering_n_keeps_a_winding_road _ =
    let c = console ~north_jitter:n_jitter origin in
    assert_that
      (walk ~dash_from_px:None c winding_road)
      (is_ok_and_holds (equal_to ()));
    assert_that
      (max_off_route c origin winding_road)
      (le (module Float_order) 5.);
    assert_that c.releases (equal_to 1)

  let max_swing c =
    List.fold_left (fun m h -> Float.max m (Float.abs (h -. 90.))) 0. c.headings

  (* A straight road east, the camera on it: jittering N reads turn it at most
     5 degrees. *)
  let test_jittering_n_on_a_straight_road _ =
    let straight =
      List.init 5 (fun i -> waypoint i (float_of_int ((i + 1) * 60), 0.))
    in
    let c = console ~north_jitter:n_jitter origin in
    assert_that
      (walk ~dash_from_px:None c straight)
      (is_ok_and_holds (equal_to ()));
    assert_that (max_swing c) (le (module Float_order) 5.);
    near_end c straight

  (* 12.02's ride_to_lump points on Violet (testing-16): from below the third
     ledge down the coastal road on south_province_six, about 1 s apart. With
     jittering N reads the ride keeps within 3 px of them. *)
  let coastal_road =
    List.mapi waypoint
      [
        (703., 372.);
        (680., 383.);
        (656., 391.);
        (643., 397.);
        (634., 404.);
        (623., 412.);
        (615., 419.);
        (603., 427.);
        (594., 436.);
        (588., 443.);
        (578., 452.);
        (548., 491.);
        (538., 500.);
        (527., 508.);
        (518., 516.);
        (510., 523.);
        (503., 531.);
      ]

  let test_12_02_coastal_road_replayed _ =
    let start : Leg.point = { x = 733.; y = 367. } in
    let c = console ~heading:261.7 ~north_jitter:n_jitter start in
    assert_that
      (walk ~dash_from_px:None c coastal_road)
      (is_ok_and_holds (equal_to ()));
    assert_that
      (max_off_route c start coastal_road)
      (le (module Float_order) 3.);
    assert_that c.releases (equal_to 1);
    near_end c coastal_road

  (* A straight road east, the camera on it: one N read 15 degrees off turns
     it at most 5 degrees. *)
  let test_one_n_misread_on_a_straight_road _ =
    let straight =
      List.init 5 (fun i -> waypoint i (float_of_int ((i + 1) * 60), 0.))
    in
    let c = console ~north_jitter:(fun n -> if n = 5 then 15. else 0.) origin in
    assert_that
      (walk ~dash_from_px:None c straight)
      (is_ok_and_holds (equal_to ()));
    assert_that (max_swing c) (le (module Float_order) 5.);
    near_end c straight

  (* 12.01's ride_valley_road points on Scarlet (testing-43), from below Area
     One Central's Pokecenter: a hairpin at (531, 997), then south-east down
     the valley road. Dashing with jittering N reads, the ride keeps within
     5 px of the road past the hairpin. *)
  let valley_road =
    List.mapi waypoint
      [
        (614., 918.);
        (615., 930.);
        (612., 942.);
        (606., 957.);
        (601., 968.);
        (592., 977.);
        (579., 982.);
        (564., 987.);
        (531., 997.);
        (550., 1016.);
        (557., 1033.);
        (595., 1080.);
        (624., 1126.);
        (664., 1172.);
        (707., 1217.);
        (739., 1268.);
        (757., 1298.);
        (763., 1323.);
      ]

  let test_12_01_valley_road_dashed _ =
    let start : Leg.point = { x = 601.; y = 898. } in
    let c = console ~heading:150. ~north_jitter:n_jitter start in
    assert_that
      (walk ~dash_from_px:(Some 80.) c valley_road)
      (is_ok_and_holds (equal_to ()));
    let past_hairpin =
      List.filter (fun (p : Leg.point) -> p.y > 1045.) c.trail
    in
    assert_that
      (List.fold_left
         (fun m p -> Float.max m (off_route start valley_road p))
         0. past_hairpin)
      (le (module Float_order) 5.);
    assert_that c.releases (equal_to 1);
    near_end c valley_road

  (* The camera faces away from the road, and a wild battle starts while it
   turns (testing-17 of 12.02): the N goes, so the turn fails unread. The
   battle is fought, the turn made again and the ride goes on. *)
  let test_battle_in_turn_is_fought _ =
    let c = console ~heading:270. ~battle_in_turn:true { x = 0.; y = 0. } in
    assert_that (walk c road) (is_ok_and_holds (equal_to ()));
    assert_that c.faces (equal_to 2);
    near_end c road

  (* A straight course east to x = 600, steered at 20 px ahead of the read. *)
  let east_course : SR.course =
    {
      start = 0;
      length_px = 600.;
      steer_at =
        (fun ~passed (p : Leg.point) ->
          if p.x >= 600. then None
          else Some (passed, ({ x = p.x +. 20.; y = 0. } : Leg.point)));
    }

  let ride_east c =
    SR.ride (ride_steps c) ~physics:Sv_walk.Map_walk.ride_physics ~dash:false
      ~from:origin east_course

  (* Where a lost ride's end hands the held walk: its [from] moved [ridden_ms]
     along its heading. *)
  let lost_end = function
    | SR.Lost { from; heading; ridden_ms; _ } ->
        Some
          (Sv_walk.Dead_reckoning.reckon Sv_walk.Map_walk.ride_physics from
             ~heading ~hold_ms:ridden_ms)
    | Arrived _ | Interrupted _ -> None

  (* 12.02's ride_to_lump on Violet (testing-19): on the ridge's narrow neck
     the minimap matched 9, 19 and 24 px behind the player along the ridge
     (the third agreeing with the second), then right again. The ride trusted
     the slipped reads, so the right ones lay too far ahead and it stopped
     lost, handing on the last slipped read: the held walk took the right
     read 49 px off it for a misread. Handed the last read it steered on,
     the held walk's reckoned end lies near the player. *)
  let test_reads_sliding_back_hand_on_the_steered_read _ =
    let slip = function 10 -> 9. | 11 -> 19. | 12 -> 24. | _ -> 0. in
    let bend n (p : Leg.point) : Leg.point = { p with x = p.x -. slip n } in
    let c = console ~bend origin in
    let ending = ride_east c in
    let off =
      Result.map (fun e -> Option.map (distance c.at) (lost_end e)) ending
    in
    assert_that off
      (is_ok_and_holds (is_some_and (le (module Float_order) 10.)))

  (* Reads 5 px either side of the road in turn: each trusted, none agreeing
     with the spot the ride had the player at, so none steers. The ride stops
     within about a second instead of riding the whole course unsteered. *)
  let test_no_steering_read_stops_the_ride _ =
    let bend n (p : Leg.point) : Leg.point =
      if n < 4 then p else { p with y = (if n mod 2 = 0 then 5. else -5.) }
    in
    let c = console ~bend origin in
    let ending = ride_east c in
    assert_that
      (Result.map
         (function SR.Lost { ridden_ms; _ } -> Some ridden_ms | _ -> None)
         ending)
      (is_ok_and_holds (is_some_and (le (module Int_order) (5 * SR.chunk_ms))));
    assert_that c.at.x (le (module Float_order) 100.)

  (* Aim points on a ride that holds a quarter too long: the confirm reads the
     first hold 15 px past its pin, more than an aim's arrival (12 px), so the
     pin is aimed at again; the read within it is where the next leg aims
     from. *)
  let test_aim_confirm_read_off_its_pin_aims_again _ =
    let c = console { x = 0.; y = 0. } in
    let xs = ref [] in
    let steps = map_steps c in
    let steps =
      {
        steps with
        walk_forward =
          (fun ~stick_deg ~hold_ms ->
            ignore (steps.walk_forward ~stick_deg ~hold_ms:(hold_ms * 5 / 4));
            xs := c.at.x :: !xs;
            hold_ms);
      }
    in
    let route =
      [
        { (waypoint 0 (60., 0.)) with name = "ridge" };
        { (waypoint 1 (120., 0.)) with name = "neck" };
      ]
    in
    assert_that
      (Sv_walk.Steered_route.walk_route steps
         { steps = ride_steps c; dash_from_px = None }
         ~confirm:[ "ridge" ] ~aim:[ "ridge"; "neck" ] ~name:"test" ~by:Ride
         route)
      (is_ok_and_holds (equal_to ()));
    assert_that c.holds (equal_to 3);
    assert_that (List.rev !xs)
      (matching
         (function
           | [ _; again; _ ] -> Some (Float.abs (again -. 60.)) | _ -> None)
         (le (module Float_order) 12.));
    assert_that c.at.x (gt (module Float_order) 120.)

  (* A wild battle that starts as an aim's full hold ends (a crowded cave):
     it is fought before the confirm opens the map, which no battle allows. *)
  let test_aim_fights_a_battle_before_its_confirm _ =
    let c = console { x = 0.; y = 0. } in
    let steps = map_steps c in
    let held = ref 0 in
    let steps =
      {
        steps with
        walk_forward =
          (fun ~stick_deg ~hold_ms ->
            let ms = steps.walk_forward ~stick_deg ~hold_ms in
            incr held;
            if !held = 1 then c.in_battle <- true;
            ms);
        read_on_map =
          (fun ~around ->
            if c.in_battle then
              Error (Engine_run.Failure.cause "map_failed" "in a battle")
            else steps.read_on_map ~around);
      }
    in
    let route = [ { (waypoint 0 (60., 0.)) with name = "ridge" } ] in
    assert_that
      (Sv_walk.Steered_route.walk_route steps
         { steps = ride_steps c; dash_from_px = None }
         ~confirm:[ "ridge" ] ~aim:[ "ridge" ] ~name:"test" ~by:Ride route)
      (is_ok_and_holds (equal_to ()));
    assert_that c.in_battle (equal_to false)

  (* An aim's check is the map alone: when the map does not read, the next
     leg aims from the hold's end, never from the minimap (which a cave
     misreads, a standing read 80 px off), and reaches the next pin. *)
  let test_aim_takes_no_minimap_read _ =
    let c = console { x = 0.; y = 0. } in
    let steps = map_steps c in
    let steps =
      {
        steps with
        read_on_map =
          (fun ~around:_ ->
            Error (Engine_run.Failure.cause "map_position_not_read" "no read"));
        read_position =
          (fun ~last ->
            if c.holds = 0 then steps.read_position ~last
            else Ok (Some { Leg.x = 60.; y = 80. }));
      }
    in
    let route =
      [
        { (waypoint 0 (60., 0.)) with name = "ridge" };
        { (waypoint 1 (120., 0.)) with name = "neck" };
      ]
    in
    assert_that
      (Sv_walk.Steered_route.walk_route steps
         { steps = ride_steps c; dash_from_px = None }
         ~confirm:[ "ridge" ] ~aim:[ "ridge"; "neck" ] ~name:"test" ~by:Ride
         route)
      (is_ok_and_holds (equal_to ()));
    assert_that
      (distance c.at { x = 120.; y = 0. })
      (le (module Float_order) 8.)

  (* An aim hold a rock stops 60 px short of its pin (12.02, Violet): the
     confirm searches the map from the leg's start to the pin, reads the ride
     where it stopped, and the next leg aims from there. A window round the
     pin alone would miss it, and the next leg would aim from the pin. *)
  let test_aim_stopped_short_reads_where_it_stopped _ =
    let c = console { x = 0.; y = 0. } in
    let steps = map_steps c in
    let steps =
      {
        steps with
        walk_forward =
          (fun ~stick_deg ~hold_ms ->
            let ms = if c.holds = 0 then hold_ms / 2 else hold_ms in
            ignore (steps.walk_forward ~stick_deg ~hold_ms:ms);
            hold_ms);
        read_on_map =
          (fun ~around:(hint, radius) ->
            if distance c.at hint <= radius then Ok c.at
            else Error (Engine_run.Failure.cause "map_position_not_read" "none"));
      }
    in
    let route =
      [
        { (waypoint 0 (120., 0.)) with name = "ridge" };
        { (waypoint 1 (120., 60.)) with name = "neck" };
      ]
    in
    assert_that
      (Sv_walk.Steered_route.walk_route steps
         { steps = ride_steps c; dash_from_px = None }
         ~confirm:[ "ridge" ] ~aim:[ "ridge"; "neck" ] ~name:"test" ~by:Ride
         route)
      (is_ok_and_holds (equal_to ()));
    assert_that
      (distance c.at { x = 120.; y = 60. })
      (le (module Float_order) 8.)

  (* Three aim points round two corners, none a confirm. *)
  let aim_corners =
    [
      { (waypoint 0 (60., 0.)) with name = "ridge" };
      { (waypoint 1 (60., 60.)) with name = "neck" };
      { (waypoint 2 (120., 60.)) with name = "ford" };
    ]

  let aim_names = [ "ridge"; "neck"; "ford" ]

  (* A run of aim points is one hold: the camera is faced once, the stick
     turns at each pin, and no held walk is made. *)
  let test_aim_run_rides_its_points_in_one_hold _ =
    let c = console { x = 0.; y = 0. } in
    assert_that
      (Sv_walk.Steered_route.walk_route (map_steps c)
         { steps = ride_steps c; dash_from_px = None }
         ~aim:aim_names ~name:"test" ~by:Ride aim_corners)
      (is_ok_and_holds (equal_to ()));
    assert_that c.faces (equal_to ~printer:string_of_int 1);
    assert_that c.holds (equal_to ~printer:string_of_int 0);
    assert_that c.releases (equal_to ~printer:string_of_int 1);
    near_end c aim_corners

  (* A run's legs too are sized at a route's ride_speed: the three 60 px
     legs are 18 s of stick held at 10 px/s, not the usual speed's 13.5 s. *)
  let test_ride_speed_sizes_an_aim_run _ =
    let c = console { x = 0.; y = 0. } in
    let ride = ride_steps c in
    let held_ms = ref 0 in
    let count (cmd : Wire.command) =
      match cmd with
      | Press { left_stick = Some _; hold_ms; _ } ->
          held_ms := !held_ms + hold_ms
      | _ -> ()
    in
    let queue cs =
      List.iter count cs;
      ride.queue cs
    in
    ignore
      (Sv_walk.Steered_route.walk_route ~ride_speed:slow_px_per_s (map_steps c)
         { steps = { ride with queue }; dash_from_px = None }
         ~aim:aim_names ~name:"test" ~by:Ride aim_corners
        : (unit, Engine_run.Failure.cause) result);
    assert_that !held_ms (equal_to ~printer:string_of_int 18_000)

  (* A run ends at its first confirm point. A wall stops the run's hold 30 px
     short of it: the confirm reads the ride there and the pin is aimed at
     again, one held walk. *)
  let test_aim_run_confirm_read_off_its_pin_aims_again _ =
    let blocked = ref true in
    let c = console ~wall:(fun p -> !blocked && p.y > 30.) { x = 0.; y = 0. } in
    let steps = map_steps c in
    let steps =
      {
        steps with
        read_on_map =
          (fun ~around ->
            blocked := false;
            steps.read_on_map ~around);
      }
    in
    let route = [ List.nth aim_corners 0; List.nth aim_corners 1 ] in
    assert_that
      (Sv_walk.Steered_route.walk_route steps
         { steps = ride_steps c; dash_from_px = None }
         ~confirm:[ "neck" ] ~aim:aim_names ~name:"test" ~by:Ride route)
      (is_ok_and_holds (equal_to ()));
    assert_that c.holds (equal_to ~printer:string_of_int 1);
    near_end c route

  (* A wild battle halfway down a run's second leg: the run resumes from
     where the battle left the ride, at the leg it was cut on, and never goes
     back toward the first pin. *)
  let test_aim_run_cut_by_a_battle_resumes_at_its_leg _ =
    let c = console { x = 0.; y = 0. } in
    let steps = map_steps c in
    let leg_ms = 60. /. Sv_walk.Map_walk.ride_physics.speed *. 1000. in
    let steps =
      {
        steps with
        face =
          (fun ~heading_deg ->
            let faced = steps.face ~heading_deg in
            if c.faces = 1 then c.battle_at <- Some (c.clock +. (leg_ms *. 1.5));
            faced);
      }
    in
    assert_that
      (Sv_walk.Steered_route.walk_route steps
         { steps = ride_steps c; dash_from_px = None }
         ~aim:aim_names ~name:"test" ~by:Ride aim_corners)
      (is_ok_and_holds (equal_to ()));
    assert_that c.faces (equal_to ~printer:string_of_int 2);
    assert_that c.holds (equal_to ~printer:string_of_int 0);
    let after_battle =
      List.filteri
        (fun i _ -> i < List.length c.trail - c.trail_at_battle)
        c.trail
    in
    assert_that
      (List.fold_left
         (fun y (p : Leg.point) -> Float.min y p.y)
         60. after_battle)
      (ge (module Float_order) 20.);
    near_end c aim_corners

  (* A route east then south: a point beside the corner's second segment
     lies its distance from that segment, not from the first. *)
  let test_off_route_px _ =
    let route =
      Sv_walk.Route_course.make ~physics:Sv_walk.Map_walk.ride_physics
        ~prev:(pt 0. 0.)
        [ wp "east" 100. 0.; wp "south" 100. 100. ]
    in
    assert_that
      (Sv_walk.Route_course.off_route_px route (pt 107. 60.))
      (float_equal 7.)

  (* 12.02's ridge on south_province_six (Violet testing-21): a narrow ridge,
     east, then south-east, then east again, 10 px either side of its line,
     the sea beyond. Two minimap reads in three land 60 to 70 px off it (the
     Pokemon icons there), and every other map check reads 65 px off it, in the
     sea. *)
  let ridge =
    [
      waypoint 0 (60., 0.);
      waypoint 1 (120., 0.);
      waypoint 2 (160., 40.);
      waypoint 3 (200., 80.);
      waypoint 4 (260., 80.);
    ]

  let ridge_half_px = 10.

  let off_ridge (p : Leg.point) =
    let corners =
      ({ x = 0.; y = 0. } : Leg.point)
      :: List.map (fun (w : Leg.waypoint) -> w.pin) ridge
    in
    let rec go best = function
      | a :: (b :: _ as rest) ->
          go (Float.min best (Sv_walk.Leg_line.distance (a, b) p)) rest
      | _ -> best
    in
    go Float.infinity corners

  let max_off_ridge c =
    List.fold_left (fun m p -> Float.max m (off_ridge p)) 0. c.trail

  let ridge_bend n (p : Leg.point) : Leg.point =
    match n mod 3 with
    | _ when p.x < 50. -> p
    | 1 -> { x = p.x +. 8.; y = p.y +. 62. }
    | 2 -> { x = p.x -. 30.; y = p.y -. 66. }
    | _ -> p

  (* A hold of [hold_ms] at [speed], each 10 ms on the trail. *)
  let ride_held c ~speed hold_ms =
    let rec go left =
      if left > 0. then (
        move c ~speed (Float.min step_ms left);
        c.trail <- c.at :: c.trail;
        go (left -. step_ms))
    in
    go (float_of_int hold_ms);
    c.clock <- c.clock +. float_of_int hold_ms;
    hold_ms

  let ridge_map_steps c =
    let checks = ref 0 in
    {
      (map_steps c) with
      read_on_map =
        (fun ~around:_ ->
          incr checks;
          Ok
            (if !checks mod 2 = 1 && c.at.x >= 50. then
               { c.at with y = c.at.y +. 65. }
             else c.at));
      walk_forward =
        (fun ~stick_deg ~hold_ms ->
          c.holds <- c.holds + 1;
          let camera = c.heading in
          c.heading <- camera +. stick_deg;
          let held =
            ride_held c ~speed:Sv_walk.Map_walk.ride_physics.speed hold_ms
          in
          c.heading <- camera;
          held);
    }

  let walk_ridge ?steady c =
    Sv_walk.Steered_route.walk_route ?steady (ridge_map_steps c)
      { steps = ride_steps c; dash_from_px = None }
      ~name:"test" ~by:Ride ridge

  (* Today: the ride, lost on the misreads, hands on to the held walk, which
     takes a map check in the sea for a position and rides a long hold from
     it: it leaves the ridge. *)
  let test_ridge_misreads_drive_a_ride_off _ =
    let c = console ~bend:ridge_bend { x = 0.; y = 0. } in
    ignore (walk_ridge c : (unit, Engine_run.Failure.cause) result);
    assert_that (max_off_ridge c) (gt (module Float_order) 30.)

  (* The ride's speed at the steady tilt in the fake: as measured on console
     A (12.02 on Violet, 105 steady holds of 400 ms or more: median 5.3 px/s,
     5.4 for holds of 1 s or more). *)
  let steady_speed = 5.3

  (* The stick at [stick_deg] off the camera moves the player that way; the
     camera stays where it is. The N reads unless [no_north]. *)
  let steady_steps ?(no_north = false) c : Sv_walk.Steady_ride.game_steps =
    {
      ride_slowly =
        (fun ~stick_deg ~hold_ms ->
          c.holds <- c.holds + 1;
          let camera = c.heading in
          c.heading <- camera +. stick_deg;
          let held = ride_held c ~speed:steady_speed hold_ms in
          c.heading <- camera;
          held);
      on_land = (fun p -> Some (off_ridge p <= ridge_half_px));
      read_heading =
        (fun () -> if no_north then None else Some (Float.rem c.heading 360.));
    }

  let ridge_steady c : Sv_walk.Steady_ride.points =
    {
      names = List.map (fun (w : Leg.waypoint) -> w.name) (List.tl ridge);
      steps = steady_steps c;
    }

  (* The same ridge, its points steady: the ride stands and reads until two
     reads agree on the ridge, refusing those off it and the map checks in
     the sea, and rides short slow holds: it stays on the ridge and reaches
     its end. *)
  let test_steady_ride_stays_on_the_ridge _ =
    let c = console ~bend:ridge_bend { x = 0.; y = 0. } in
    assert_that
      (walk_ridge ~steady:(ridge_steady c) c)
      (is_ok_and_holds (equal_to ()));
    assert_that (max_off_ridge c) (le (module Float_order) ridge_half_px);
    near_end c ridge

  (* A signpost on the ridge, a little right of its line (3 px across): the
     ride presses into it and reads the same spot after each hold. *)
  let signpost (p : Leg.point) = distance p { x = 90.; y = 2. } < 3.

  (* A fence across the whole ridge: no step aside gets by. *)
  let fence (p : Leg.point) = p.x >= 88. && p.x <= 92.

  (* A steady hold that reads the same spot after it steps aside and rides
     on: past the signpost to the ridge's end, still on it. *)
  let test_steady_ride_steps_around_a_signpost _ =
    let c = console ~wall:signpost { x = 0.; y = 0. } in
    assert_that
      (walk_ridge ~steady:(ridge_steady c) c)
      (is_ok_and_holds (equal_to ()));
    assert_that (max_off_ridge c) (le (module Float_order) ridge_half_px);
    near_end c ridge

  (* Blocked after each step aside, the ride fails [steady_blocked] within a
     few holds rather than press on until the event's time runs out. *)
  let test_steady_ride_blocked_fails_soon _ =
    let c = console ~wall:fence { x = 0.; y = 0. } in
    assert_that
      (walk_ridge ~steady:(ridge_steady c) c)
      (is_error_and_holds
         (field
            (fun (f : Engine_run.Failure.cause) -> f.code)
            (equal_to "steady_blocked")));
    assert_that c.holds (le (module Int_order) 12)

  (* 12.02 by the signpost below the icons: a short steady leg east past the
     sign (8 px, radius 3), then south. Aimed 20 px ahead the ride
     would cut the corner straight into the sign; it must reach each steady
     point within its radius first. *)
  let around_sign : Leg.waypoint list =
    [
      { name = "to_sign"; pin = { x = 40.; y = 0. }; stop_radius = 3. };
      { name = "past_sign"; pin = { x = 48.; y = 2. }; stop_radius = 3. };
      { name = "below_sign"; pin = { x = 48.; y = 30. }; stop_radius = 3. };
    ]

  let sign (p : Leg.point) = distance p { x = 41.; y = 6. } < 3.

  let test_steady_ride_reaches_a_short_leg_pin _ =
    let c = console ~wall:sign { x = 0.; y = 0. } in
    let steady : Sv_walk.Steady_ride.points =
      {
        names = List.map (fun (w : Leg.waypoint) -> w.name) around_sign;
        steps = { (steady_steps c) with on_land = (fun _ -> Some true) };
      }
    in
    assert_that
      (Sv_walk.Steered_route.walk_route ~steady (map_steps c)
         { steps = ride_steps c; dash_from_px = None }
         ~name:"test" ~by:Ride around_sign)
      (is_ok_and_holds (equal_to ()));
    let past = (List.nth around_sign 1).pin in
    assert_that
      (List.fold_left
         (fun m p -> Float.min m (distance p past))
         infinity c.trail)
      (le (module Float_order) 3.);
    near_end c around_sign

  (* A steady stretch back west, behind the camera (east): the stick points
     the ride there and the camera never turns. *)
  let west_ridge = [ waypoint 0 (-30., 0.); waypoint 1 (-60., 0.) ]

  let walk_west ?no_north c =
    let steady : Sv_walk.Steady_ride.points =
      {
        names = List.map (fun (w : Leg.waypoint) -> w.name) west_ridge;
        steps =
          { (steady_steps ?no_north c) with on_land = (fun _ -> Some true) };
      }
    in
    Sv_walk.Steered_route.walk_route ~steady (map_steps c)
      { steps = ride_steps c; dash_from_px = None }
      ~name:"test" ~by:Ride west_ridge

  let test_steady_target_behind_turns_no_camera _ =
    let c = console ~heading:90. { x = 0.; y = 0. } in
    assert_that (walk_west c) (is_ok_and_holds (equal_to ()));
    assert_that c.faces (equal_to 0);
    assert_that c.heading (float_equal 90.);
    near_end c west_ridge

  (* With no N to read, the ride turns the camera as before. *)
  let test_steady_without_north_turns_the_camera _ =
    let c = console ~heading:90. { x = 0.; y = 0. } in
    assert_that (walk_west ~no_north:true c) (is_ok_and_holds (equal_to ()));
    assert_that c.faces (gt (module Int_order) 0);
    near_end c west_ridge

  (* 12.02 past the icons below the sign (Scarlet testing-36): a straight
     steady stretch east where, between [x0] and [x1], every read, minimap
     and map check alike, lands 18 px off the line, as the icons on the
     minimap pull it. *)
  let icon_stretch = [ waypoint 0 (60., 0.); waypoint 1 (120., 0.) ]

  let walk_past_icons ~x0 ~x1 c =
    let pulled (p : Leg.point) : Leg.point =
      if p.x >= x0 && p.x <= x1 then { p with y = p.y +. 18. } else p
    in
    let steady : Sv_walk.Steady_ride.points =
      {
        names = List.map (fun (w : Leg.waypoint) -> w.name) icon_stretch;
        steps = { (steady_steps c) with on_land = (fun _ -> Some true) };
      }
    in
    let walk_steps =
      {
        (map_steps c) with
        read_position = (fun ~last:_ -> Ok (Some (pulled c.at)));
        read_on_map = (fun ~around:_ -> Ok (pulled c.at));
      }
    in
    Sv_walk.Steered_route.walk_route ~steady walk_steps
      { steps = ride_steps c; dash_from_px = None }
      ~name:"test" ~by:Ride icon_stretch

  (* A short stretch of pulled reads: a few short blind steps on the
     reckoned position carry the ride past it to reads that agree again. *)
  let test_steady_blind_steps_past_icons _ =
    let c = console { x = 0.; y = 0. } in
    assert_that
      (walk_past_icons ~x0:40. ~x1:50. c)
      (is_ok_and_holds (equal_to ()));
    near_end c icon_stretch

  (* A long stretch of pulled reads: at most three blind steps, then
     [steady_no_fix], the ride not far past where the reads went: at most a
     hold and three blind steps of 10 px. *)
  let test_steady_blind_steps_are_bounded _ =
    let c = console { x = 0.; y = 0. } in
    assert_that
      (walk_past_icons ~x0:40. ~x1:200. c)
      (is_error_and_holds
         (field
            (fun (f : Engine_run.Failure.cause) -> f.code)
            (equal_to "steady_no_fix")));
    assert_that c.at.x
      (le (module Float_order) (40. +. Sv_walk.Steady_ride.step_px +. 30.))

  (* Holds sized at the steady tilt's speed cover about what they aim at, a
     step each: a 120 px straight stretch takes few more holds than it has
     steps. *)
  let test_steady_holds_cover_their_step _ =
    let c = console { x = 0.; y = 0. } in
    assert_that
      (walk_past_icons ~x0:infinity ~x1:infinity c)
      (is_ok_and_holds (equal_to ()));
    near_end c icon_stretch;
    assert_that c.holds
      (le
         (module Int_order)
         (int_of_float (Float.ceil (120. /. Sv_walk.Steady_ride.step_px)) + 2))

  let contains part line =
    let n = String.length part in
    let rec at i =
      i + n <= String.length line && (String.sub line i n = part || at (i + 1))
    in
    at 0

  (* 12.02 on the ridge (Violet testing-51): past the bend, two minimap reads
     agree on a spot by the route's start, 60 px and more behind the ride but
     on the line. The ride refuses them, as no hold covers that much, and
     goes on along the ridge. *)
  let test_steady_refuses_a_jump_back _ =
    let c = console { x = 0.; y = 0. } in
    let lines = ref [] in
    let jumps = ref 0 in
    let read_jumping ~last:_ =
      if c.at.x >= 140. && !jumps < 2 then (
        incr jumps;
        Ok (Some ({ x = 62.; y = 0. } : Leg.point)))
      else Ok (Some c.at)
    in
    let walk_steps =
      {
        (ridge_map_steps c) with
        read_position = read_jumping;
        read_on_map = (fun ~around:_ -> Ok c.at);
        log = (fun l -> lines := l :: !lines);
      }
    in
    assert_that
      (Sv_walk.Steered_route.walk_route ~steady:(ridge_steady c) walk_steps
         { steps = ride_steps c; dash_from_px = None }
         ~name:"test" ~by:Ride ridge)
      (is_ok_and_holds (equal_to ()));
    assert_that !jumps (equal_to 2);
    assert_that (max_off_ridge c) (le (module Float_order) ridge_half_px);
    assert_that
      (List.exists (contains "px from the last fix: not a position") !lines)
      (equal_to true);
    near_end c ridge

  (* Held walk (Map_walk.walk_route) on the fake console: camera-relative
     stick steering, no-north fallback, sidestep, restart step, long dash,
     and wild battle interrupts. *)
  let held_route = [ waypoint 0 (0., 60.); waypoint 1 (-60., 60.) ]

  let test_held_walk_90_and_180_turns_no_camera _ =
    let c = console ~heading:90. { x = 0.; y = 0. } in
    assert_that
      (MW.walk_route (map_steps c) ~name:"test" ~by:Ride held_route)
      (is_ok_and_holds (equal_to ()));
    assert_that c.faces (equal_to 0);
    assert_that c.heading (float_equal 90.);
    near_end c held_route

  let test_held_walk_without_north_falls_back_to_face _ =
    let c = console ~heading:90. { x = 0.; y = 0. } in
    assert_that
      (MW.walk_route
         (map_steps ~no_north:true c)
         ~name:"test" ~by:Ride held_route)
      (is_ok_and_holds (equal_to ()));
    assert_that c.faces (ge (module Int_order) 2);
    near_end c held_route

  let test_held_walk_sidestep_off_camera _ =
    let post (p : Leg.point) = distance p { x = -10.; y = -2. } < 3. in
    let c = console ~heading:90. ~wall:post { x = 0.; y = 0. } in
    let steps = map_steps c in
    let walk_forward ~stick_deg ~hold_ms =
      c.holds <- c.holds + 1;
      let camera = c.heading in
      c.heading <- camera +. stick_deg;
      let held =
        ride_held c ~speed:Sv_walk.Map_walk.ride_physics.speed hold_ms
      in
      c.heading <- camera;
      held
    in
    let goal = [ waypoint 0 (-60., 0.) ] in
    assert_that
      (MW.walk_route { steps with walk_forward } ~name:"test" ~by:Ride goal)
      (is_ok_and_holds (equal_to ()));
    assert_that c.faces (equal_to 0);
    assert_that c.heading (float_equal 90.);
    near_end c goal

  let test_held_walk_restart_step_off_camera _ =
    let blocked = ref true in
    let c =
      console ~heading:90.
        ~wall:(fun p -> !blocked && p.x < -10.)
        { x = 0.; y = 0. }
    in
    let steps = map_steps c in
    let restarts = ref 0 in
    let read_position ~last =
      if !blocked && c.holds = 1 then Ok None
      else if !blocked && c.holds >= 2 then (
        incr restarts;
        if !restarts >= 4 then blocked := false;
        Ok (Some c.at))
      else steps.read_position ~last
    in
    let goal = [ waypoint 0 (-40., 0.) ] in
    assert_that
      (MW.walk_route { steps with read_position } ~name:"test" ~by:Ride goal)
      (is_ok_and_holds (equal_to ()));
    assert_that c.faces (equal_to 0);
    assert_that c.heading (float_equal 90.);
    near_end c goal

  let test_held_walk_long_dash_off_camera _ =
    let c = console ~heading:90. { x = 0.; y = 0. } in
    let sent = ref [] in
    let steps = map_steps c in
    let run kind ~speed ~stick_deg ~hold_ms =
      sent := (kind, stick_deg) :: !sent;
      c.holds <- c.holds + 1;
      move ~stick:(rad stick_deg) c ~speed (float_of_int hold_ms);
      c.clock <- c.clock +. float_of_int hold_ms;
      hold_ms
    in
    let walk_forward =
      Sv_walk.Long_dash.dash_long_moves ~from_px:60.
        ~ride:(run "ride" ~speed:Sv_walk.Map_walk.ride_physics.speed)
        ~dash:(run "dash" ~speed:Sv_walk.Map_walk.dash_physics.speed)
        ~log:ignore
    in
    let route = [ waypoint 0 (-120., 0.); waypoint 1 (-120., 30.) ] in
    assert_that
      (MW.walk_route { steps with walk_forward } ~name:"test" ~by:Ride route)
      (is_ok_and_holds (equal_to ()));
    assert_that c.faces (equal_to 0);
    assert_that c.heading (float_equal 90.);
    assert_that (List.rev !sent)
      (matching
         (function
           | [ ("dash", d1); ("ride", d2) ]
             when Float.abs (d1 -. 180.) < 1. && Float.abs (d2 -. 90.) < 1. ->
               Some ()
           | _ -> None)
         (equal_to ()));
    near_end c route

  let test_held_walk_wild_battle_re_reads_camera _ =
    let c = console ~heading:90. { x = 0.; y = 0. } in
    let steps = map_steps c in
    let check_interrupt () =
      let was_in_battle = c.in_battle in
      let r = steps.check_interrupt () in
      if was_in_battle then c.heading <- 180.;
      r
    in
    let stick_degs = ref [] in
    let walk_forward ~stick_deg ~hold_ms =
      stick_degs := stick_deg :: !stick_degs;
      c.holds <- c.holds + 1;
      let ran =
        if c.holds = 1 then (
          c.in_battle <- true;
          min 1000 hold_ms)
        else hold_ms
      in
      move ~stick:(rad stick_deg) c ~speed:Sv_walk.Map_walk.ride_physics.speed
        (float_of_int ran);
      c.clock <- c.clock +. float_of_int ran;
      ran
    in
    let goal = [ waypoint 0 (-120., 0.) ] in
    assert_that
      (MW.walk_route
         { steps with check_interrupt; walk_forward }
         ~name:"test" ~by:Ride goal)
      (is_ok_and_holds (equal_to ()));
    assert_that c.faces (equal_to 0);
    assert_that (List.rev !stick_degs)
      (matching
         (function
           | [ first; second ]
             when Float.abs (first -. 180.) < 1.
                  && Float.abs (second -. 90.) < 1. ->
               Some ()
           | _ -> None)
         (equal_to ()));
    near_end c goal

  let test_held_walk_wild_battle_in_fallback_face _ =
    let c = console ~heading:90. ~battle_in_turn:true { x = 0.; y = 0. } in
    let goal = [ waypoint 0 (-60., 0.) ] in
    assert_that
      (MW.walk_route (map_steps ~no_north:true c) ~name:"test" ~by:Ride goal)
      (is_ok_and_holds (equal_to ()));
    assert_that c.faces (equal_to 2);
    near_end c goal

  let tests =
    [
      "held walk steers 90 and 180 deg off camera without turning"
      >:: test_held_walk_90_and_180_turns_no_camera;
      "held walk without N falls back to turning the camera"
      >:: test_held_walk_without_north_falls_back_to_face;
      "held walk sidestep steers off camera without turning"
      >:: test_held_walk_sidestep_off_camera;
      "held walk restart step steers off camera without turning"
      >:: test_held_walk_restart_step_off_camera;
      "held walk long dash steers off camera without turning"
      >:: test_held_walk_long_dash_off_camera;
      "held walk wild battle re-reads camera heading on resume"
      >:: test_held_walk_wild_battle_re_reads_camera;
      "held walk wild battle in fallback face is fought and turns again"
      >:: test_held_walk_wild_battle_in_fallback_face;
      "steady holds cover their step" >:: test_steady_holds_cover_their_step;
      "a steady ride refuses a read that jumps back along the route"
      >:: test_steady_refuses_a_jump_back;
      "a steady ride takes short blind steps past a stretch of misreads"
      >:: test_steady_blind_steps_past_icons;
      "a steady ride's blind steps are bounded"
      >:: test_steady_blind_steps_are_bounded;
      "a steady target behind the rider turns no camera"
      >:: test_steady_target_behind_turns_no_camera;
      "a steady ride with no N turns the camera"
      >:: test_steady_without_north_turns_the_camera;
      "a steady ride reaches a short leg's pin before the next leg"
      >:: test_steady_ride_reaches_a_short_leg_pin;
      "a steady ride steps around a signpost"
      >:: test_steady_ride_steps_around_a_signpost;
      "a steady ride blocked again and again fails soon"
      >:: test_steady_ride_blocked_fails_soon;
      "a point beside the route lies its distance from the line"
      >:: test_off_route_px;
      "an aim confirm read off its pin is aimed at again"
      >:: test_aim_confirm_read_off_its_pin_aims_again;
      "an aim fights a battle before its confirm"
      >:: test_aim_fights_a_battle_before_its_confirm;
      "an aim takes no minimap read" >:: test_aim_takes_no_minimap_read;
      "an aim stopped short reads where it stopped"
      >:: test_aim_stopped_short_reads_where_it_stopped;
      "an aim run rides its points in one hold"
      >:: test_aim_run_rides_its_points_in_one_hold;
      "a route's ride_speed sizes a run of aim points"
      >:: test_ride_speed_sizes_an_aim_run;
      "an aim run's confirm read off its pin is aimed at again"
      >:: test_aim_run_confirm_read_off_its_pin_aims_again;
      "an aim run cut by a battle resumes at its leg"
      >:: test_aim_run_cut_by_a_battle_resumes_at_its_leg;
      "a 10-point route rides in one hold, released at the end"
      >:: test_ten_points_one_release;
      "a ride's stated start is read before it moves"
      >:: test_start_is_read_before_a_ride;
      "a ride's unread start is taken as given, with no read before it moves"
      >:: test_unread_start_is_not_read_before_a_ride;
      "a route's ride_speed sizes an aim point's hold"
      >:: test_ride_speed_sizes_an_aim_hold;
      "a route's ride_speed sizes a held walk"
      >:: test_ride_speed_sizes_a_held_walk;
      "a held walk to the last point on an unconfirmed estimate fails"
      >:: test_last_point_unconfirmed_fails;
      "a held walk to the last point read on the map passes"
      >:: test_last_point_confirmed_on_the_map_passes;
      "the stick stays held between chunks" >:: test_stick_held_between_chunks;
      "a 600 px dash takes at most 1.5 times the ideal" >:: test_long_dash_pace;
      "a camera 20 deg off turns while riding"
      >:: test_heading_converges_while_riding;
      "after a wild battle the ride goes on without riding back"
      >:: test_battle_goes_on_without_riding_back;
      "after a wild battle the ride resumes from the nearest segment"
      >:: test_battle_resumes_from_nearest_segment;
      "wrong reads in a row do not steer the ride"
      >:: test_wrong_reads_do_not_steer;
      "one read off the road does not steer the ride"
      >:: test_one_offset_read_does_not_steer;
      "jittering N reads keep the ride on a winding road"
      >:: test_jittering_n_keeps_a_winding_road;
      "jittering N reads barely turn the camera on a straight road"
      >:: test_jittering_n_on_a_straight_road;
      "one N read 15 degrees off barely turns the camera"
      >:: test_one_n_misread_on_a_straight_road;
      "12.02's coastal road replayed with jittering N reads"
      >:: test_12_02_coastal_road_replayed;
      "12.01's valley road dashed with jittering N reads"
      >:: test_12_01_valley_road_dashed;
      "a wild battle that starts in a turn is fought, then the ride goes on"
      >:: test_battle_in_turn_is_fought;
      "reads sliding back along the road hand on the steered read"
      >:: test_reads_sliding_back_hand_on_the_steered_read;
      "no read to steer on stops the ride within a second"
      >:: test_no_steering_read_stops_the_ride;
      "a narrow ridge's misreads drive a ride off it"
      >:: test_ridge_misreads_drive_a_ride_off;
      "a steady ride stays on the ridge through its misreads"
      >:: test_steady_ride_stays_on_the_ridge;
    ]
end

let test_camera_relative_stick_without_facing _ =
  let stick_degs = ref [] in
  let steps, turns, walks =
    fake_game_steps
      ~read_camera_heading:(fun () -> Some 90.)
      ~stick_degs
      [ Some (pt 100. 100.); Some (pt 100. 70.); Some (pt 70. 70.) ]
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Walk
      [ wp "north" 100. 70.; wp "west" 70. 70. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that !turns (equal_to []);
  assert_that (List.length !walks) (equal_to 2);
  assert_that (List.rev !stick_degs) (equal_to [ 270.; 180. ])

let test_camera_unread_falls_back_to_face_and_zero_stick _ =
  let stick_degs = ref [] in
  let steps, turns, _ =
    fake_game_steps
      ~read_camera_heading:(fun () -> None)
      ~stick_degs
      [ Some (pt 100. 100.); Some (pt 100. 70.); Some (pt 70. 70.) ]
  in
  let res =
    MW.walk_route steps ~name:"test" ~by:Walk
      [ wp "north" 100. 70.; wp "west" 70. 70. ]
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  assert_that (List.rev !turns) (equal_to [ 0.; 270. ]);
  assert_that (List.rev !stick_degs) (equal_to [ 0.; 0. ])

let test_dash_forward_at_stick_deg _ =
  let cmds = ref [] in
  let submit cs = cmds := !cmds @ cs in
  let stick_near ex ey (s : Wire.stick) =
    let x, y = (s :> float * float) in
    Float.abs (x -. ex) < 1e-6 && Float.abs (y -. ey) < 1e-6
  in
  Sv_actions.Story_input.dash_forward ~stick_deg:180. submit ~hold_ms:1000
    ~release_ms:400;
  assert_that !cmds
    (matching
       (function
         | [
             Wire.Press
               {
                 left_stick = Some s1;
                 buttons = [];
                 hold_ms = 400;
                 cooldown_ms = 0;
                 _;
               };
             Wire.Press
               {
                 left_stick = Some s2;
                 buttons = [ Wire.LStick ];
                 hold_ms = 600;
                 cooldown_ms = 400;
                 _;
               };
           ]
           when stick_near 0. (-1.) s1 && stick_near 0. (-1.) s2 ->
             Some ()
         | _ -> None)
       (equal_to ()));
  cmds := [];
  Sv_actions.Story_input.dash_forward ~stick_deg:90. submit ~hold_ms:300
    ~release_ms:400;
  assert_that !cmds
    (matching
       (function
         | [
             Wire.Press
               {
                 left_stick = Some s;
                 buttons = [];
                 hold_ms = 300;
                 cooldown_ms = 400;
                 _;
               };
           ]
           when stick_near 1. 0. s ->
             Some ()
         | _ -> None)
       (equal_to ()))

let () =
  run_test_tt_main
    ("Sv_walk.Map_walk"
    >::: [
           "camera-relative stick steers without calling face"
           >:: test_camera_relative_stick_without_facing;
           "unread camera falls back to face and stick 0"
           >:: test_camera_unread_falls_back_to_face_and_zero_stick;
           "dash_forward holds angled stick through lead and LStick click"
           >:: test_dash_forward_at_stick_deg;
           "map checks within the budget pass"
           >:: test_map_checks_within_the_budget_pass;
           "a map check past the budget fails"
           >:: test_map_check_past_the_budget_fails;
           "a confirm waypoint on estimates fails"
           >:: test_confirm_waypoint_on_estimates_fails;
           "a confirm waypoint corrects from the map"
           >:: test_confirm_waypoint_corrects_from_the_map;
           "a hold into a confirm waypoint is capped"
           >:: test_hold_into_a_confirm_waypoint_is_capped;
           "a confirm waypoint on agreeing minimap reads opens no map"
           >:: test_confirm_waypoint_on_agreeing_minimap_opens_no_map;
           "a confirm waypoint's minimap pair off the pin opens the map"
           >:: test_confirm_waypoint_minimap_off_the_pin_opens_the_map;
           "a map read after a battle is not checked again"
           >:: test_map_read_after_a_battle_is_not_checked_again;
           "09.09: a jump after a battle is checked on the map"
           >:: test_09_09_jump_after_a_battle_is_checked_on_the_map;
           "a walk rejoins the leg's line after a battle"
           >:: test_walk_rejoins_the_leg_line_after_a_battle;
           "the leg line's rejoin point" >:: test_leg_line_rejoin;
           "a leg interrupted again and again fails"
           >:: test_endless_interrupts_fail;
           "each waypoint counts its own interrupts"
           >:: test_each_waypoint_counts_its_own_interrupts;
           "seven battles on one leg walk on"
           >:: test_seven_interrupts_on_one_leg_walk_on;
           "a turn into a wild battle walks on after it"
           >:: test_turn_into_battle_walks_on;
           "a turn into a wild battle turns again"
           >:: test_turn_into_battle_turns_again;
           "a turn that fails again after the battle fails"
           >:: test_turn_failing_again_fails;
           "two waypoints with drift correction"
           >:: test_two_waypoints_and_correction;
           "talk started skips remaining route" >:: test_talk_stops_route_early;
           "a battle started skips remaining route"
           >:: test_battle_stops_route_early;
           "wild battle flee restarts leg cleanly" >:: test_flee_restarts_leg;
           "a ride dashes its long moves, again after a battle"
           >:: test_long_moves_dash;
           "a cut dash counts the ride's ms for its distance"
           >:: test_cut_dash_counts_ride_ms;
           "no plausible read after a battle goes on from before it"
           >:: test_battle_with_no_plausible_read_goes_on_from_before;
           "unreadable minimap twice fails with map_pin_not_read"
           >:: test_pin_not_read_fails;
           "stuck after two corrections fails with leg_off_target"
           >:: test_off_target_after_corrections;
           "a stuck hold steps aside" >:: test_stuck_hold_steps_aside;
           "a ride pressed on a wall fails as stalled"
           >:: test_pressed_on_a_wall_fails_as_stalled;
           "the stall watch resets on a new best"
           >:: test_stall_watch_resets_on_a_new_best;
           "a moving hold does not step aside"
           >:: test_moving_hold_does_not_step_aside;
           "ride method uses faster measured physics"
           >:: test_ride_uses_faster_physics;
           "a read farther than the hold could go is dropped"
           >:: test_misread_far_away_is_dropped;
           "a far read that comes back, with no map, is not taken"
           >:: test_far_read_that_repeats_is_not_taken;
           "estimates in a row carry over to the next waypoint"
           >:: test_estimates_carry_over_waypoints;
           "a missed read after a hold takes the hold's end"
           >:: test_missed_read_reckons_hold;
           "an arrival on an estimate reads once more near it"
           >:: test_arrival_on_estimate_reads_near_it;
           "a first read far from the first waypoint is read again near it"
           >:: test_far_first_read_is_read_again_near_the_waypoint;
           "reads that agree far from the plan's start fail"
           >:: test_far_first_read_fails_at_the_plan_start;
           "no read at the plan's start fails" >:: test_unread_start_fails;
           "an unread start is taken as given, with no read before the hold"
           >:: test_unread_start_is_taken_as_given;
           "an unread start makes none of the reads that would fail it"
           >:: test_unread_start_skips_reads_that_would_fail;
           "one misread at the plan's start is read past"
           >:: test_one_misread_at_the_start_is_skipped;
           "a map check near the start confirms it"
           >:: test_map_check_confirms_the_start;
           "a map check that reads off the start fails off_start"
           >:: test_map_check_elsewhere_fails_off_start;
           "a failed map check at the start fails off_start"
           >:: test_failed_map_check_fails_off_start;
           "unmeasured move method fails with bad_args"
           >:: test_unmeasured_method_fails;
           "a read off the hold's end is checked on the map"
           >:: test_read_off_the_hold_is_checked_on_the_map;
           "a far read that comes back is checked on the map"
           >:: test_repeated_jump_is_checked_on_the_map;
           "a far first read is checked on the map"
           >:: test_far_first_read_is_checked_on_the_map;
           "a far first read fallback logs retry instead of map check"
           >:: test_far_first_read_fallback_log_names_retry;
           "direction_unread keeps a close previous heading"
           >:: test_direction_unread_keeps_close_previous_heading;
           "direction_unread fails when the turn is large"
           >:: test_direction_unread_fails_on_large_turn;
           "direction_unread fails after a wild battle cleared the heading"
           >:: test_direction_unread_fails_after_battle;
           "direction_unread measures gap from the last real turn"
           >:: test_direction_unread_measures_gap_from_last_real_turn;
           "a read on the hold's end opens no map"
           >:: test_read_on_the_hold_opens_no_map;
           "a second read on the hold's end opens no map"
           >:: test_second_read_on_the_hold_opens_no_map;
           "a failed map check goes on from the estimate"
           >:: test_failed_map_check_goes_on_from_the_estimate;
           "an unconfirmed estimate at the walk's end fails"
           >:: test_unconfirmed_estimate_at_the_end_fails;
           "an estimate two reads and the map contradict walks on from them"
           >:: test_estimate_contradicted_by_two_reads_walks_on;
           "far reads off an estimate are read on the map"
           >:: test_far_reads_off_an_estimate_read_on_the_map;
           "far reads off an estimate with no map are not taken"
           >:: test_far_reads_off_an_estimate_with_no_map_are_not_taken;
           "a restart no closer than the last steps aside"
           >:: test_restart_in_place_steps_aside;
           "a restart that progresses does not step aside"
           >:: test_restart_that_progresses_does_not_step_aside;
           "restarts that creep closer do not step aside"
           >:: test_restart_that_creeps_does_not_step_aside;
           "an arrival no reads confirm is read on the map"
           >:: test_unread_arrival_is_read_on_the_map;
           "an arrival neither reads nor the map confirm stays unconfirmed"
           >:: test_unread_arrival_with_no_map_stays_unconfirmed;
           "a map that does not close fails the walk"
           >:: test_map_that_does_not_close_fails;
           "the tolerance grows with the hold" >:: test_reckon_tolerance;
           "a battle mid-ride goes on from the ridden part"
           >:: test_battle_mid_ride_goes_on_from_the_ridden_part;
           "a hold from an estimate is capped"
           >:: test_hold_from_an_estimate_is_capped;
           "a read off the ride after a battle is checked on the map"
           >:: test_read_off_the_ride_after_a_battle_is_checked_on_the_map;
           "09.06's ice_02 battles replayed" >:: test_ice_02_battles_replayed;
           "capped holds keep the correction budget"
           >:: test_capped_holds_keep_the_correction_budget;
           "a battle before a walk checks the read"
           >:: test_battle_before_a_walk_checks_the_read;
         ]
         @ Steered.tests)
