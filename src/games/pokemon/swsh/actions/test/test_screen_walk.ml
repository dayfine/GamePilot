(* Tests for [Swsh_actions.Screen_walk] motion-flow stall and wall-slide
   handling. [fake_game_steps] stands in for the live Switch daemon by feeding
   scripted [core.motion_flow@1] frame batches into [race], returning canned
   screen observations from [read_screen], and capturing log lines in memory. *)

open OUnit2
open Matchers
module Walk = Swsh_actions.Screen_walk
module Rules = Swsh_rules
module Leg = Engine_rules.Stick_leg
module Failure = Engine_run.Failure
module MF = Motion_flow

let make_flow ?(dx = 0.0) ?(dy = 0.0) ?speed ?(div = 0.0) ?(response = 0.85)
    ?(coherence = 0.95) ?(dt_ms = 60.0) () : Wire.Motion_flow.t =
  let speed = match speed with Some s -> s | None -> Float.hypot dx dy in
  { dx; dy; speed; div; response; coherence; dt_ms; cells = None }

let frame ~t_ms flow : Walk.motion_frame =
  { at_ms = t_ms; flow = Some flow; area = None }

(* Image flow for walking along [heading_deg] (0 = north/up -> dy > 0,
   90 = east/right -> dx < 0) at [speed_per_s] picture units/sec. *)
let moving_flow ~heading_deg ~speed_per_s ?(dt_ms = 60.0) ?(response = 0.85) ()
    =
  let rad = heading_deg *. Float.pi /. 180.0 in
  let step = speed_per_s *. dt_ms /. 1000.0 in
  let dx = -.step *. Float.sin rad in
  let dy = step *. Float.cos rad in
  make_flow ~dx ~dy ~speed:step ~response ~dt_ms ()

let stalled_flow ?(dt_ms = 60.0) ?(response = 0.92) () =
  make_flow ~dx:0.0 ~dy:0.0 ~speed:0.0 ~response ~dt_ms ()

let fade_flow ?(dt_ms = 60.0) () =
  make_flow ~dx:0.0 ~dy:0.0 ~speed:0.0 ~response:0.05 ~coherence:0.0 ~dt_ms ()

let warmup_flow () =
  make_flow ~dx:0.0 ~dy:0.0 ~speed:0.0 ~response:0.0 ~coherence:0.0 ~dt_ms:0.0
    ()

let make_frames ~start_ms ~step_ms count make_mf =
  List.init count (fun i ->
      let t_ms = start_ms +. (Float.of_int i *. step_ms) in
      frame ~t_ms (make_mf i))

let is_ok =
  matching ~msg:"Ok ()"
    (function Ok () -> Some () | Error _ -> None)
    (equal_to ())

let is_error_code expected_code =
  matching ~msg:("Error " ^ expected_code)
    (function Error (c : Failure.cause) -> Some c.code | Ok () -> None)
    (equal_to expected_code)

let has_substring sub =
  matching ~msg:("contains " ^ sub)
    (fun s -> if Strings.Contains.substring s sub then Some true else None)
    (equal_to true)

let fake_game_steps ~race_batches ?(screens = [ Walk.Overworld ]) () =
  let batches = ref race_batches in
  let screen_q = ref screens in
  let race_calls = ref 0 in
  let frames_seen = ref 0 in
  let logs = ref [] in
  let screen_t = ref 0.0 in
  let in_stop = ref false in
  let rec feed stop = function
    | [] -> Walk.Finished
    | f :: rest ->
        incr frames_seen;
        in_stop := true;
        let stopped = stop f in
        in_stop := false;
        if stopped then Walk.Stopped f else feed stop rest
  in
  let race _cmd ~stop ~until_screen:_ =
    incr race_calls;
    match !batches with
    | [] -> Walk.Finished
    | frames :: rest ->
        batches := rest;
        feed stop frames
  in
  let read_screen () =
    screen_t := !screen_t +. 50.0;
    match !screen_q with
    | [] -> Walk.{ at_ms = !screen_t; observation = Overworld }
    | [ last ] -> Walk.{ at_ms = !screen_t; observation = last }
    | obs :: rest ->
        screen_q := rest;
        Walk.{ at_ms = !screen_t; observation = obs }
  in
  let steps : Walk.game_steps =
    {
      submit = ignore;
      race;
      confirm_control = (fun () -> Ok ());
      read_screen;
      watch_area_banner = (fun walk -> walk ());
      log =
        (fun line ->
          assert_that !in_stop (equal_to ~printer:string_of_bool false);
          logs := line :: !logs);
    }
  in
  (steps, race_calls, frames_seen, logs)

let test_stall_stops_early _ =
  (* 20 frames at 50 ms step = 950 ms available, all stalled.
     Grace = 150 ms (frames at 0, 50, 100, 150), stall_window = 300 ms
     (stalls at t = 450 ms, frame index 9 -> 10 frames seen out of 20). *)
  let leg0_frames =
    make_frames ~start_ms:0.0 ~step_ms:50.0 20 (fun _ -> stalled_flow ())
  in
  let steps, race_calls, frames_seen, logs =
    fake_game_steps ~race_batches:[ leg0_frames; [] ] ()
  in
  let walk : Rules.walk =
    {
      legs =
        [
          { Leg.angle_deg = 90.0; walk_ms = 2000 };
          { Leg.angle_deg = 0.0; walk_ms = 1000 };
        ];
      style = Steer;
      endpoint = None;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
    }
  in
  let result = Walk.run steps walk in
  assert_that result (is_error_code "walk_stalled");
  (* Cancelled leg 0 early and never started leg 1. *)
  assert_that !race_calls (equal_to ~printer:string_of_int 1);
  assert_that !frames_seen (equal_to ~printer:string_of_int 10);
  assert_that (List.length !logs) (equal_to ~printer:string_of_int 1);
  let log_line = List.hd !logs in
  assert_that log_line (has_substring "leg 0");
  assert_that log_line (has_substring "heading 90.0 deg");
  assert_that log_line (has_substring "elapsed 450 ms")

let test_stall_persists_across_last_leg_slices _ =
  (* A last leg that must ignore an early endpoint (earliest_end_ms) is still
     sliced into 250 ms chunks: stalled frames span slice 1 (0..200 ms) and
     slice 2 (250..500 ms), tripping at 450 ms without ever starting slice 3
     or 4. *)
  let slice1 =
    make_frames ~start_ms:0.0 ~step_ms:50.0 5 (fun _ -> stalled_flow ())
  in
  let slice2 =
    make_frames ~start_ms:250.0 ~step_ms:50.0 6 (fun _ -> stalled_flow ())
  in
  let steps, race_calls, frames_seen, _logs =
    fake_game_steps ~race_batches:[ slice1; slice2; []; [] ]
      ~screens:[ Overworld; Overworld; Overworld ]
      ()
  in
  let walk : Rules.walk =
    {
      legs = [ { Leg.angle_deg = 0.0; walk_ms = 1000 } ];
      style = Steer;
      endpoint = Some Fade_black;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 0;
      earliest_end_ms = 1;
      area = None;
    }
  in
  let result = Walk.run steps walk in
  assert_that result (is_error_code "walk_stalled");
  assert_that !race_calls (equal_to ~printer:string_of_int 2);
  assert_that !frames_seen (equal_to ~printer:string_of_int 10)

let test_last_leg_is_one_hold _ =
  (* A last leg with no earliest end is one race: its stalled frames trip at
     450 ms inside that one hold. *)
  let frames =
    make_frames ~start_ms:0.0 ~step_ms:50.0 20 (fun _ -> stalled_flow ())
  in
  let steps, race_calls, frames_seen, _logs =
    fake_game_steps ~race_batches:[ frames ] ~screens:[ Overworld ] ()
  in
  let walk : Rules.walk =
    {
      legs = [ { Leg.angle_deg = 0.0; walk_ms = 1000 } ];
      style = Steer;
      endpoint = Some Fade_black;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
    }
  in
  let result = Walk.run steps walk in
  assert_that result (is_error_code "walk_stalled");
  assert_that !race_calls (equal_to ~printer:string_of_int 1);
  assert_that !frames_seen (equal_to ~printer:string_of_int 10)

let test_fade_does_not_trigger_false_stall _ =
  (* Warm-up frame, then moving, then 12 consecutive black-fade frames
     (600 ms > stall_window_ms) with low response: must NOT trip stall. *)
  let frames =
    frame ~t_ms:0.0 (warmup_flow ())
    :: make_frames ~start_ms:50.0 ~step_ms:50.0 4 (fun _ ->
           moving_flow ~heading_deg:0.0 ~speed_per_s:0.25 ())
    @ make_frames ~start_ms:250.0 ~step_ms:50.0 12 (fun _ -> fade_flow ())
  in
  let steps, race_calls, _frames_seen, logs =
    fake_game_steps ~race_batches:[ frames ] ~screens:[ Endpoint Fade_black ] ()
  in
  let walk : Rules.walk =
    {
      legs = [ { Leg.angle_deg = 0.0; walk_ms = 250 } ];
      style = Steer;
      endpoint = Some Fade_black;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
    }
  in
  let result = Walk.run steps walk in
  assert_that result is_ok;
  assert_that !race_calls (equal_to ~printer:string_of_int 1);
  assert_that !logs (equal_to [])

let test_free_walking_completes_normally _ =
  let frames =
    make_frames ~start_ms:0.0 ~step_ms:50.0 15 (fun _ ->
        moving_flow ~heading_deg:90.0 ~speed_per_s:0.20 ())
  in
  let steps, race_calls, frames_seen, logs =
    fake_game_steps ~race_batches:[ frames ] ~screens:[ Overworld ] ()
  in
  let walk : Rules.walk =
    {
      legs = [ { Leg.angle_deg = 90.0; walk_ms = 750 } ];
      style = Steer;
      endpoint = None;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
    }
  in
  let result = Walk.run steps walk in
  assert_that result is_ok;
  assert_that !race_calls (equal_to ~printer:string_of_int 1);
  assert_that !frames_seen (equal_to ~printer:string_of_int 15);
  assert_that !logs (equal_to [])

let test_wall_slide_logs_on_steer_not_free_camera _ =
  (* Command heading 0 deg (north), but actual flow moves at 70 deg
     (70 deg error > 45 deg threshold) for > 400 ms after 150 ms grace. *)
  let slide_frames =
    make_frames ~start_ms:0.0 ~step_ms:50.0 16 (fun _ ->
        moving_flow ~heading_deg:70.0 ~speed_per_s:0.20 ())
  in
  let steps_steer, _, _, logs_steer =
    fake_game_steps ~race_batches:[ slide_frames ] ~screens:[ Overworld ] ()
  in
  let steer_walk : Rules.walk =
    {
      legs = [ { Leg.angle_deg = 0.0; walk_ms = 800 } ];
      style = Steer;
      endpoint = None;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
    }
  in
  assert_that (Walk.run steps_steer steer_walk) is_ok;
  assert_that (List.length !logs_steer) (equal_to ~printer:string_of_int 1);
  let line = List.hd !logs_steer in
  assert_that line (has_substring "wall-slide");
  assert_that line (has_substring "cmd 0.0 deg");
  assert_that line (has_substring "observed 70.0 deg");
  assert_that line (has_substring "err 70.0 deg");
  (* Same frames on a Free_camera walk must not log wall-slide. *)
  let steps_free, _, _, logs_free =
    fake_game_steps ~race_batches:[ slide_frames ] ~screens:[ Overworld ] ()
  in
  let free_walk = { steer_walk with style = Free_camera } in
  assert_that (Walk.run steps_free free_walk) is_ok;
  assert_that !logs_free (equal_to [])

let test_default_config_and_probe_valid _ =
  let s = Walk.default_motion.stall in
  assert_that
    (MF.Stall_detector.config ~r_min:s.r_min ~v_min:s.v_min
       ~startup_grace_ms:s.startup_grace_ms ~stall_window_ms:s.stall_window_ms)
    (matching ~msg:"valid stall config"
       (function Ok _ -> Some true | Error _ -> None)
       (equal_to true));
  (match Walk.default_motion.wall_slide with
  | None -> assert_failure "expected default wall_slide config"
  | Some w ->
      assert_that
        (MF.Wall_slide_detector.config ~r_min:w.r_min ~v_min:w.v_min
           ~max_angle_error_deg:w.max_angle_error_deg
           ~startup_grace_ms:w.startup_grace_ms
           ~slide_window_ms:w.slide_window_ms)
        (matching ~msg:"valid wall_slide config"
           (function Ok _ -> Some true | Error _ -> None)
           (equal_to true)));
  let picture : Wire.box = { x = 0.0; y = 0.0; w = 1.0; h = 1.0 } in
  let specs = Swsh_readers.Overworld_flow.probes ~picture in
  assert_that (List.length specs) (equal_to ~printer:string_of_int 1);
  let spec = List.hd specs in
  assert_that spec.id (equal_to Swsh_readers.Overworld_flow.probe_id);
  assert_that spec.kind (equal_to "core.motion_flow@1");
  match spec.motion_flow with
  | None -> assert_failure "expected motion_flow params on probe spec"
  | Some params ->
      assert_that params.min_dt_ms (float_equal ~epsilon:1e-6 60.0);
      assert_that params.scale (float_equal ~epsilon:1e-6 0.25);
      assert_that params.grid.cols (equal_to ~printer:string_of_int 3);
      assert_that params.grid.rows (equal_to ~printer:string_of_int 2)

let make_waypoint_leg ~from_node ~to_node ~heading_deg ~duration_ms ~stop :
    Pokemon_waypoint.Route_compiler.leg =
  {
    from_node;
    to_node;
    heading_deg;
    duration_ms;
    stop;
    wall_slide = None;
    grass = false;
    expected_distance = 100.0;
  }

let test_stop_on_stall_advances_to_next_leg _ =
  (* Leg 0 stalls at frame 10 of 20; with [stop_on_stall:true], the stall counts
     as normal arrival, logs wall-arrival, and advances cleanly to leg 1. *)
  let leg0_frames =
    make_frames ~start_ms:0.0 ~step_ms:50.0 20 (fun _ -> stalled_flow ())
  in
  let leg1_frames =
    make_frames ~start_ms:0.0 ~step_ms:50.0 8 (fun _ ->
        moving_flow ~heading_deg:0.0 ~speed_per_s:0.20 ())
  in
  let steps, race_calls, frames_seen, logs =
    fake_game_steps
      ~race_batches:[ leg0_frames; leg1_frames ]
      ~screens:[ Overworld; Overworld ] ()
  in
  let walk : Rules.walk =
    {
      legs =
        [
          { Leg.angle_deg = 90.0; walk_ms = 2000 };
          { Leg.angle_deg = 0.0; walk_ms = 400 };
        ];
      style = Steer;
      endpoint = None;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
    }
  in
  let result = Walk.run ~stop_on_stall:true steps walk in
  assert_that result is_ok;
  assert_that !race_calls (equal_to ~printer:string_of_int 2);
  assert_that !frames_seen (equal_to ~printer:string_of_int 18);
  assert_that (List.length !logs) (equal_to ~printer:string_of_int 1);
  let log_line = List.hd !logs in
  assert_that log_line (has_substring "wall-arrival");
  assert_that log_line (has_substring "leg 0")

let test_waypoint_wall_leg_arrives_and_non_wall_fails _ =
  (* Compiled route [Wall; Time]: Wall leg stalls early and returns Ok (),
     advancing to the Time leg which completes normally. *)
  let wall_frames =
    make_frames ~start_ms:0.0 ~step_ms:50.0 20 (fun _ -> stalled_flow ())
  in
  let time_frames =
    make_frames ~start_ms:0.0 ~step_ms:50.0 6 (fun _ ->
        moving_flow ~heading_deg:0.0 ~speed_per_s:0.22 ())
  in
  let route =
    [
      make_waypoint_leg ~from_node:"a" ~to_node:"b" ~heading_deg:90.0
        ~duration_ms:2000 ~stop:Wall;
      make_waypoint_leg ~from_node:"b" ~to_node:"c" ~heading_deg:0.0
        ~duration_ms:300 ~stop:Time;
    ]
  in
  let steps, race_calls, frames_seen, logs =
    fake_game_steps
      ~race_batches:[ wall_frames; time_frames ]
      ~screens:[ Overworld; Overworld ] ()
  in
  assert_that (Walk.run_waypoint_legs steps route) is_ok;
  assert_that !race_calls (equal_to ~printer:string_of_int 2);
  assert_that !frames_seen (equal_to ~printer:string_of_int 16);
  assert_that (List.length !logs) (equal_to ~printer:string_of_int 1);
  assert_that (List.hd !logs) (has_substring "wall-arrival");
  (* If the non-wall Time leg stalls instead, it still fails fast. *)
  let steps_fail, race_calls_fail, _, _ =
    fake_game_steps
      ~race_batches:[ wall_frames; wall_frames ]
      ~screens:[ Overworld; Overworld ] ()
  in
  assert_that
    (Walk.run_waypoint_legs steps_fail route)
    (is_error_code "walk_stalled");
  assert_that !race_calls_fail (equal_to ~printer:string_of_int 2)

let test_waypoint_wall_leg_ignores_fade_and_warmup _ =
  (* Warm-up frame + moving + 12 black-fade frames on a Wall leg: must NOT
     prematurely complete the wall leg (no wall-arrival log, all 17 frames
     consumed). *)
  let frames =
    frame ~t_ms:0.0 (warmup_flow ())
    :: make_frames ~start_ms:50.0 ~step_ms:50.0 4 (fun _ ->
           moving_flow ~heading_deg:90.0 ~speed_per_s:0.25 ())
    @ make_frames ~start_ms:250.0 ~step_ms:50.0 12 (fun _ -> fade_flow ())
  in
  let route =
    [
      make_waypoint_leg ~from_node:"a" ~to_node:"b" ~heading_deg:90.0
        ~duration_ms:1000 ~stop:Wall;
    ]
  in
  let steps, race_calls, frames_seen, logs =
    fake_game_steps ~race_batches:[ frames ] ~screens:[ Overworld ] ()
  in
  assert_that (Walk.run_waypoint_legs steps route) is_ok;
  assert_that !race_calls (equal_to ~printer:string_of_int 1);
  assert_that !frames_seen (equal_to ~printer:string_of_int 17);
  assert_that !logs (equal_to [])

let test_wall_slide_does_not_log_inside_stop _ =
  (* Live [Effects.race] runs [~stop] outside the [Show_log] effect handler, so
     [steps.log] must never be invoked while [~stop] is executing. Trigger a
     wall-slide and confirm the slide message is flushed only after [race]
     returns (guarded by [in_stop] in [fake_game_steps]). *)
  let slide_frames =
    make_frames ~start_ms:0.0 ~step_ms:50.0 16 (fun _ ->
        moving_flow ~heading_deg:70.0 ~speed_per_s:0.20 ())
  in
  let steps, race_calls, _, logs =
    fake_game_steps ~race_batches:[ slide_frames ] ~screens:[ Overworld ] ()
  in
  let walk : Rules.walk =
    {
      legs = [ { Leg.angle_deg = 0.0; walk_ms = 800 } ];
      style = Steer;
      endpoint = None;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
    }
  in
  assert_that (Walk.run steps walk) is_ok;
  assert_that !race_calls (equal_to ~printer:string_of_int 1);
  assert_that (List.length !logs) (equal_to ~printer:string_of_int 1);
  let line = List.hd !logs in
  assert_that line (has_substring "wall-slide");
  assert_that line (has_substring "err 70.0 deg")

let test_run_step_deducts_elapsed_and_drops_completed _ =
  (* Leg 0 finishes cleanly; leg 1 stalls after 100 ms grace + 350 ms slow/stall
     window out of 2000 ms. [run_step] must drop leg 0 and only deduct the
     100 ms of non-stalled time, leaving 1900 ms remaining on leg 1. *)
  let leg0_frames =
    make_frames ~start_ms:0.0 ~step_ms:50.0 10 (fun _ ->
        moving_flow ~heading_deg:90.0 ~speed_per_s:0.20 ())
  in
  let leg1_frames =
    make_frames ~start_ms:1000.0 ~step_ms:50.0 20 (fun _ -> stalled_flow ())
  in
  let steps, _, _, _ =
    fake_game_steps
      ~race_batches:[ leg0_frames; leg1_frames ]
      ~screens:[ Overworld; Overworld ] ()
  in
  let walk : Rules.walk =
    {
      legs =
        [
          { Leg.angle_deg = 90.0; walk_ms = 500 };
          { Leg.angle_deg = 0.0; walk_ms = 2000 };
        ];
      style = Steer;
      endpoint = None;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 500;
      earliest_end_ms = 0;
      area = None;
    }
  in
  match Walk.run_step steps walk with
  | Walk.Done -> assert_failure "expected Interrupted on leg 1 stall"
  | Walk.Interrupted { remaining; stalled; slide_heading_deg; cause; _ } ->
      assert_that stalled (equal_to true);
      assert_that slide_heading_deg (equal_to None);
      assert_that cause.code (equal_to "walk_stalled");
      assert_that remaining.wait_before_ms (equal_to ~printer:string_of_int 0);
      assert_that remaining.legs
        (equal_to [ { Leg.angle_deg = 0.0; walk_ms = 1900 } ])

let test_run_step_records_slide_heading_before_stall _ =
  (* Leg slides along 70 deg for 600 ms then stalls: [run_step] should report
     [slide_heading_deg = Some 70.0] so the caller can sidestep along the
     unblocked heading. *)
  let slide_then_stall =
    make_frames ~start_ms:0.0 ~step_ms:50.0 14 (fun _ ->
        moving_flow ~heading_deg:70.0 ~speed_per_s:0.20 ())
    @ make_frames ~start_ms:700.0 ~step_ms:50.0 12 (fun _ -> stalled_flow ())
  in
  let steps, _, _, _ =
    fake_game_steps ~race_batches:[ slide_then_stall ] ~screens:[ Overworld ] ()
  in
  let walk : Rules.walk =
    {
      legs = [ { Leg.angle_deg = 0.0; walk_ms = 3000 } ];
      style = Steer;
      endpoint = None;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
    }
  in
  match Walk.run_step steps walk with
  | Walk.Done -> assert_failure "expected Interrupted on stall after slide"
  | Walk.Interrupted { stalled; slide_heading_deg; _ } -> (
      assert_that stalled (equal_to true);
      match slide_heading_deg with
      | None -> assert_failure "expected Some slide_heading_deg"
      | Some deg -> assert_that deg (float_equal ~epsilon:1e-3 70.0))

let test_run_step_excludes_battle_intro_spin_and_stall _ =
  (* Walk east (90 deg) for 1000 ms, then simulate a wild-battle intro:
     1000 ms of camera zoom/spin at 240 deg (150 deg error > 90 deg) followed
     by 350 ms of stalled frames. Only the 1000 ms of forward progress should
     be deducted from the 5500 ms leg, leaving 4500 ms to resume. *)
  let forward =
    make_frames ~start_ms:0.0 ~step_ms:50.0 21 (fun _ ->
        moving_flow ~heading_deg:90.0 ~speed_per_s:0.25 ())
  in
  let spin =
    make_frames ~start_ms:1050.0 ~step_ms:50.0 20 (fun _ ->
        moving_flow ~heading_deg:240.0 ~speed_per_s:0.15 ())
  in
  let stall =
    make_frames ~start_ms:2050.0 ~step_ms:50.0 10 (fun _ -> stalled_flow ())
  in
  let steps, _, _, _ =
    fake_game_steps
      ~race_batches:[ forward @ spin @ stall ]
      ~screens:[ Overworld ] ()
  in
  let walk : Rules.walk =
    {
      legs = [ { Leg.angle_deg = 90.0; walk_ms = 5500 } ];
      style = Steer;
      endpoint = None;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
    }
  in
  match Walk.run_step steps walk with
  | Walk.Done -> assert_failure "expected Interrupted on battle-intro stall"
  | Walk.Interrupted { remaining; stalled; _ } ->
      assert_that stalled (equal_to true);
      assert_that remaining.legs
        (equal_to [ { Leg.angle_deg = 90.0; walk_ms = 4500 } ])

(* A free-camera ride whose flow is too faint to read (rain) for 2 s on leg 1,
   then stalls as a battle starts. [remaining] counts only 100 ms of startup
   grace as progress; [ridden_ms] holds the 1950 ms the stick was held before
   the stall began, so [Walk_remaining.after_battle] leaves 3050 ms. *)
let test_run_step_reports_ridden_time _ =
  let faint _ = make_flow ~response:0.1 ~coherence:0.0 () in
  let leg1 =
    make_frames ~start_ms:0.0 ~step_ms:50.0 40 faint
    @ make_frames ~start_ms:2000.0 ~step_ms:50.0 12 (fun _ -> stalled_flow ())
  in
  let steps, _, _, _ =
    fake_game_steps ~race_batches:[ []; leg1 ] ~screens:[ Overworld ] ()
  in
  let walk : Rules.walk =
    {
      legs =
        [
          { Leg.angle_deg = 0.0; walk_ms = 1000 };
          { Leg.angle_deg = 0.0; walk_ms = 5000 };
        ];
      style = Free_camera;
      endpoint = None;
      stop_on_wall = false;
      stop_on_area = false;
      stall_check = true;
      wait_before_ms = 0;
      earliest_end_ms = 0;
      area = None;
    }
  in
  match Walk.run_step steps walk with
  | Walk.Done -> assert_failure "expected Interrupted on the stall"
  | Walk.Interrupted { remaining; stopped_leg; ridden_ms; _ } ->
      assert_that stopped_leg (equal_to ~printer:string_of_int 1);
      assert_that ridden_ms (equal_to ~printer:string_of_int 1950);
      assert_that
        (Swsh_actions.Walk_remaining.after_battle walk ~remaining ~stopped_leg
           ~ridden_ms)
          .legs
        (equal_to [ { Leg.angle_deg = 0.0; walk_ms = 3050 } ]);
      assert_that remaining.legs
        (equal_to [ { Leg.angle_deg = 0.0; walk_ms = 4900 } ])

(* A fixed-camera room where only the player sprite moves: motion flow reads
   every frame as a stall while the player walks. *)
let lobby_walk ~stall_check : Rules.walk =
  {
    legs =
      [
        { Leg.angle_deg = 0.0; walk_ms = 1000 };
        { Leg.angle_deg = 90.0; walk_ms = 1000 };
      ];
    style = Steer;
    endpoint = Some Dialog;
    stop_on_wall = false;
    stop_on_area = false;
    stall_check;
    wait_before_ms = 0;
    earliest_end_ms = 0;
    area = None;
  }

let lobby_frames () =
  make_frames ~start_ms:0.0 ~step_ms:50.0 20 (fun _ -> stalled_flow ())

let test_stall_check_off_holds_full_time _ =
  let steps, race_calls, frames_seen, _logs =
    fake_game_steps
      ~race_batches:[ lobby_frames (); lobby_frames () ]
      ~screens:[ Overworld; Endpoint Dialog ]
      ()
  in
  assert_that (Walk.run steps (lobby_walk ~stall_check:false)) is_ok;
  assert_that !race_calls (equal_to ~printer:string_of_int 2);
  assert_that !frames_seen (equal_to ~printer:string_of_int 40);
  (* The same frames with the check on stop the first leg as a stall. *)
  let steps, race_calls, _, _ =
    fake_game_steps
      ~race_batches:[ lobby_frames (); lobby_frames () ]
      ~screens:[ Overworld; Endpoint Dialog ]
      ()
  in
  assert_that
    (Walk.run steps (lobby_walk ~stall_check:true))
    (is_error_code "walk_stalled");
  assert_that !race_calls (equal_to ~printer:string_of_int 1)

let test_stall_check_off_still_stops_on_screens _ =
  let run_with screens =
    let steps, _, _, _ =
      fake_game_steps
        ~race_batches:[ lobby_frames (); lobby_frames () ]
        ~screens ()
    in
    Walk.run steps (lobby_walk ~stall_check:false)
  in
  assert_that (run_with [ Battle ]) (is_error_code "battle_on_screen");
  assert_that (run_with [ Unknown ]) (is_error_code "walk_unknown_screen");
  assert_that (run_with [ Overworld; Overworld ]) (is_error_code "walk_no_end")

(* Area check: a one-leg walk whose frames may carry the banner's area. The
   fake counts the walks run with the banner watched; a second race batch is
   the wait for a late banner. *)
let area_walk area : Rules.walk =
  {
    legs = [ { Leg.angle_deg = 0.0; walk_ms = 500 } ];
    style = Free_camera;
    endpoint = None;
    stop_on_wall = false;
    stop_on_area = false;
    stall_check = true;
    wait_before_ms = 0;
    earliest_end_ms = 0;
    area;
  }

let banner_frames ?area ~start_ms count =
  List.map
    (fun (f : Walk.motion_frame) -> { f with area })
    (make_frames ~start_ms ~step_ms:50.0 count (fun _ ->
         moving_flow ~heading_deg:0.0 ~speed_per_s:0.20 ()))

let run_area_walk ?(after = []) area frames =
  let steps, race_calls, _, _ =
    fake_game_steps ~race_batches:[ frames; after ] ()
  in
  let watched = ref 0 in
  let steps =
    {
      steps with
      watch_area_banner =
        (fun walk ->
          incr watched;
          walk ());
    }
  in
  let result = Walk.run steps (area_walk area) in
  (result, !race_calls, !watched)

let int = equal_to ~printer:string_of_int

let test_area_banner_seen_passes _ =
  let frames =
    banner_frames ~start_ms:0.0 6
    @ banner_frames ~area:"Bridge Field" ~start_ms:300.0 4
  in
  let result, races, watched = run_area_walk (Some "Bridge Field") frames in
  assert_that result is_ok;
  assert_that races (int 1);
  assert_that watched (int 1)

let test_area_banner_late_passes _ =
  let after = banner_frames ~area:"Bridge Field" ~start_ms:600.0 2 in
  let result, races, _ =
    run_area_walk ~after (Some "Bridge Field") (banner_frames ~start_ms:0.0 10)
  in
  assert_that result is_ok;
  assert_that races (int 2)

let test_other_area_fails _ =
  let frames = banner_frames ~area:"Wedgehurst" ~start_ms:0.0 10 in
  let result, races, _ = run_area_walk (Some "Bridge Field") frames in
  assert_that result (is_error_code "wrong_area");
  assert_that races (int 2);
  match result with
  | Error cause ->
      assert_that cause.detail
        (equal_to "banner named Wedgehurst, expected Bridge Field")
  | Ok () -> ()

let test_no_area_banner_fails _ =
  let result, _, _ =
    run_area_walk (Some "Bridge Field") (banner_frames ~start_ms:0.0 10)
  in
  assert_that result (is_error_code "no_area_banner")

let test_no_area_field_ignores_banner _ =
  let frames = banner_frames ~area:"Wedgehurst" ~start_ms:0.0 10 in
  let result, races, watched = run_area_walk None frames in
  assert_that result is_ok;
  assert_that races (int 1);
  assert_that watched (int 0)

(* An area-end walk: two legs, ended by the banner, never by time. *)
let area_end_walk : Rules.walk =
  {
    (area_walk (Some "Bridge Field")) with
    legs =
      [
        { Leg.angle_deg = 0.0; walk_ms = 500 };
        { Leg.angle_deg = 90.0; walk_ms = 500 };
      ];
    stop_on_area = true;
  }

let test_area_end_stops_at_banner _ =
  let frames =
    banner_frames ~start_ms:0.0 4
    @ banner_frames ~area:"Bridge Field" ~start_ms:200.0 6
  in
  let steps, race_calls, frames_seen, logs =
    fake_game_steps ~race_batches:[ frames; banner_frames ~start_ms:0.0 10 ] ()
  in
  assert_that (Walk.run steps area_end_walk) is_ok;
  assert_that !race_calls (int 1);
  assert_that !frames_seen (int 5);
  assert_that (String.concat "\n" !logs) (has_substring "area banner showed")

let test_area_end_fails_when_legs_run_out _ =
  let steps, race_calls, _, _ =
    fake_game_steps
      ~race_batches:
        [
          banner_frames ~start_ms:0.0 10;
          banner_frames ~start_ms:500.0 10;
          banner_frames ~area:"Bridge Field" ~start_ms:1000.0 2;
        ]
      ()
  in
  assert_that (Walk.run steps area_end_walk) (is_error_code "no_area_banner");
  assert_that !race_calls (int 2)

let test_area_end_out_of_legs _ =
  assert_that
    (Swsh_actions.Area_watch.out_of_legs { area_end_walk with legs = [] })
    (is_error_code "no_area_banner");
  assert_that
    (Swsh_actions.Area_watch.out_of_legs
       { area_end_walk with legs = []; stop_on_area = false })
    is_ok

let test_resume_after_banner_drops_area _ =
  let frames =
    banner_frames ~area:"Bridge Field" ~start_ms:0.0 4
    @ make_frames ~start_ms:200.0 ~step_ms:50.0 10 (fun _ -> stalled_flow ())
  in
  let steps, _, _, _ = fake_game_steps ~race_batches:[ frames ] () in
  match Walk.run_step steps (area_walk (Some "Bridge Field")) with
  | Interrupted { remaining; stalled = true; _ } ->
      assert_that remaining.area (equal_to None)
  | Interrupted _ | Done -> assert_failure "expected a stall"

let wall_end_walk : Rules.walk =
  {
    legs = [ { Leg.angle_deg = 90.0; walk_ms = 500 } ];
    style = Steer;
    endpoint = None;
    stop_on_wall = true;
    stop_on_area = false;
    stall_check = true;
    wait_before_ms = 0;
    earliest_end_ms = 0;
    area = None;
  }

let test_wall_end_fails_when_legs_run_out _ =
  let moving =
    make_frames ~start_ms:0.0 ~step_ms:50.0 10 (fun _ ->
        moving_flow ~heading_deg:90.0 ~speed_per_s:0.20 ())
  in
  let steps, _, _, _ = fake_game_steps ~race_batches:[ moving ] () in
  assert_that (Walk.run steps wall_end_walk) (is_error_code "walk_no_wall");
  let steps, _, _, _ = fake_game_steps ~race_batches:[ moving ] () in
  assert_that
    (Walk.run ~stop_on_stall:true steps wall_end_walk)
    (is_error_code "walk_no_wall")

let test_wall_end_passes_when_stopped_on_wall _ =
  let frames =
    make_frames ~start_ms:0.0 ~step_ms:50.0 12 (fun i ->
        if i < 4 then moving_flow ~heading_deg:90.0 ~speed_per_s:0.20 ()
        else stalled_flow ())
  in
  let steps, _, _, _ = fake_game_steps ~race_batches:[ frames ] () in
  assert_that (Walk.run ~stop_on_stall:true steps wall_end_walk) is_ok

let test_done_walk_passes_when_legs_finish _ =
  let moving =
    make_frames ~start_ms:0.0 ~step_ms:50.0 10 (fun _ ->
        moving_flow ~heading_deg:90.0 ~speed_per_s:0.20 ())
  in
  let steps, _, _, _ = fake_game_steps ~race_batches:[ moving ] () in
  assert_that (Walk.run steps { wall_end_walk with stop_on_wall = false }) is_ok

let suite =
  "Swsh_actions.Screen_walk"
  >::: [
         "stall stops early" >:: test_stall_stops_early;
         "area banner seen passes" >:: test_area_banner_seen_passes;
         "area banner after the walk passes" >:: test_area_banner_late_passes;
         "other area fails" >:: test_other_area_fails;
         "no area banner fails" >:: test_no_area_banner_fails;
         "no area field ignores banner" >:: test_no_area_field_ignores_banner;
         "area end stops at the banner" >:: test_area_end_stops_at_banner;
         "area end fails when legs run out"
         >:: test_area_end_fails_when_legs_run_out;
         "area end with no legs left fails" >:: test_area_end_out_of_legs;
         "resume after banner drops area"
         >:: test_resume_after_banner_drops_area;
         "wall end fails when legs run out"
         >:: test_wall_end_fails_when_legs_run_out;
         "wall end passes when stopped on wall"
         >:: test_wall_end_passes_when_stopped_on_wall;
         "done walk passes when legs finish"
         >:: test_done_walk_passes_when_legs_finish;
         "stall persists across last-leg slices"
         >:: test_stall_persists_across_last_leg_slices;
         "last leg is one hold" >:: test_last_leg_is_one_hold;
         "fade pauses stall detector" >:: test_fade_does_not_trigger_false_stall;
         "free walking completes normally"
         >:: test_free_walking_completes_normally;
         "wall-slide logs on steer only"
         >:: test_wall_slide_logs_on_steer_not_free_camera;
         "wall-slide does not log inside race stop"
         >:: test_wall_slide_does_not_log_inside_stop;
         "default config and overworld_flow probe valid"
         >:: test_default_config_and_probe_valid;
         "stop_on_stall advances to next leg"
         >:: test_stop_on_stall_advances_to_next_leg;
         "waypoint wall leg arrives on stall and non-wall fails"
         >:: test_waypoint_wall_leg_arrives_and_non_wall_fails;
         "waypoint wall leg ignores fade and warmup"
         >:: test_waypoint_wall_leg_ignores_fade_and_warmup;
         "run_step deducts elapsed time and drops completed legs"
         >:: test_run_step_deducts_elapsed_and_drops_completed;
         "run_step records wall-slide heading before stall"
         >:: test_run_step_records_slide_heading_before_stall;
         "run_step excludes battle-intro spin and stall from remaining"
         >:: test_run_step_excludes_battle_intro_spin_and_stall;
         "run_step reports ridden time" >:: test_run_step_reports_ridden_time;
         "stall_check off holds every leg its full time"
         >:: test_stall_check_off_holds_full_time;
         "stall_check off still stops on battle, unknown, no end"
         >:: test_stall_check_off_still_stops_on_screens;
       ]

let () = run_test_tt_main suite
