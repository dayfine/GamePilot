(* Sv_rules.Keyframe_steer and the steering it gives Sv_walk.Dodge_sticks, on
   scripted fits and on replays of the daemon's core.keyframe_match@1 fits
   (probe_images, Keyframe_watch's settings) on two runs' to_rock_spot frames:
   99.47-2 walked to the rock spot; 99.55-6 started 18.6 degrees right of it
   (its first camera tap lost) and ran into the slab. The fits are in plan
   99.56's probe order: the rock spot's near and far references, then the
   waypoints door-lawn, terrace-lawn, slab and the far one again. *)
open OUnit2
open Matchers
module G = Sv_rules.Keyframe_gate
module S = Sv_rules.Keyframe_steer
module Dodge_sticks = Sv_walk.Dodge_sticks
module Walk = Sv_rules.Walk_args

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

(* A batch played frame by frame (100 ms) against readings [read t]; each
   batch's right-stick holds kept. *)
let frame_ms = 100.

let forward ms : Walk.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (0., 0.);
    hold_ms = ms;
    jump = false;
    dash = false;
  }

let fake ~read =
  let clock = ref 0. and taps = ref [] in
  let race (cs : Wire.command list) ~started ~turn =
    let start = !clock in
    started start;
    let total =
      List.fold_left
        (fun a (c : Wire.command) ->
          match c with Press { hold_ms; _ } -> a + hold_ms | _ -> a)
        0 cs
    in
    (match cs with
    | Press { right_stick = Some s; hold_ms; _ } :: _
      when fst (s :> float * float) <> 0. ->
        taps := (!clock, fst (s :> float * float), hold_ms) :: !taps
    | _ -> ());
    let rec frames () =
      if !clock -. start >= float_of_int total then None
      else (
        clock := !clock +. frame_ms;
        let seen : Dodge_sticks.seen =
          {
            pokemon = [];
            landmark = [];
            ground = None;
            marks = [];
            curious = [];
            rocks = [];
            keyframe = read !clock;
          }
        in
        if turn ~t_ms:!clock seen then Some (Dodge_sticks.Turn !clock)
        else frames ())
    in
    frames ()
  in
  let steps : Dodge_sticks.game_steps =
    {
      race;
      check_interrupt = (fun () -> Ok Sv_walk.Map_walk.Battle_over);
      reaim_after_flee = (fun _ -> Ok ());
      reaim_keyframe = (fun _ ~turned:_ ~at_ms:_ -> Ok ());
      now = (fun () -> !clock);
      failed =
        (fun code detail ->
          { Engine_run.Failure.code; detail; repeats = false });
      log = ignore;
    }
  in
  (steps, taps)

let test_walk_taps_back _ =
  let steps, taps =
    fake ~read:(fun _ -> Some [ hit 40 (-1.4); none; none; none ])
  in
  ignore (Dodge_sticks.play steps ~gap:false ~steer [ forward 2000 ]);
  match List.rev !taps with
  | (_, x, ms) :: _ ->
      assert_that x (float_equal (-1.));
      assert_that ms (equal_to 235)
  | [] -> assert_failure "no steering tap"

(* A replay's readings: each line's fits from its time on, less the gate's two. *)
let replay name =
  let num = function
    | `Int i -> float_of_int i
    | `Float f -> f
    | _ -> Float.nan
  in
  let hit_of = function
    | `List [ n; dx; dy; scale; rot ] ->
        {
          G.inliers = int_of_float (num n);
          dx = num dx;
          dy = num dy;
          scale = num scale;
          rot = num rot;
        }
    | _ -> none
  in
  In_channel.with_open_text
    ("keyframe_replays/steer-" ^ name ^ ".jsonl")
    In_channel.input_lines
  |> List.map (fun line ->
         let j = Yojson.Safe.from_string line in
         let hits =
           match Yojson.Safe.Util.member "hits" j with
           | `List (_ :: _ :: hs) -> List.map hit_of hs
           | _ -> []
         in
         (num (Yojson.Safe.Util.member "t_ms" j), hits))

let reading rows t =
  List.fold_left
    (fun got (at, hits) -> if at <= t then Some hits else got)
    None rows

let first_taps name ms =
  let steps, taps = fake ~read:(reading (replay name)) in
  ignore (Dodge_sticks.play steps ~gap:false ~steer [ forward ms ]);
  List.rev !taps

let test_replay_good_run_holds _ =
  (* 99.47-2 over its first 8.6 s: on the door-lawn heading once the
     recording's own first tap (169 ms left, read -1.3 then -19.9 degrees) has
     turned the camera, from 0.6 s: no tap. *)
  assert_that (first_taps "99.47-2" 8600) (equal_to [])

let test_replay_failed_run_corrected _ =
  (* 99.55-6 read the door-lawn picture at -1.3 degrees for its first 6.6 s,
     18.7 right of 99.47-2: its first tap was lost, the camera never turned.
     The walk taps the camera left about 237 ms (18.7 degrees) at its first
     reading in the window. *)
  match first_taps "99.55-6" 8600 with
  | (at, x, ms) :: _ ->
      assert_bool "within the first second" (at <= 1000.);
      assert_that x (float_equal (-1.));
      assert_bool "about 18.7 degrees" (ms >= 230 && ms <= 240)
  | [] -> assert_failure "no steering tap"

let () =
  run_test_tt_main
    ("keyframe_steer"
    >::: [
           "wanted heading" >:: test_wanted;
           "read" >:: test_read;
           "latest waypoint and hold" >:: test_latest_and_hold;
           "tap and probe" >:: test_tap_and_probe;
           "the walk taps back" >:: test_walk_taps_back;
           "replay: 99.47-2 holds" >:: test_replay_good_run_holds;
           "replay: 99.55-6 corrected" >:: test_replay_failed_run_corrected;
         ])
