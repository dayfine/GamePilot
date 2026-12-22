(* The key-frame gate (Sv_rules.Keyframe_gate) and the walks it ends
   (Sv_walk.Dodge_sticks with a keyframe, Sv_walk.Keyframe_pose), on scripted
   fits and on replays of three Area Zero runs' to_rock_spot legs.

   The replays (keyframe_replays/*.jsonl) hold the daemon's core.keyframe_match@1
   fits, one line per reading, made offline with the daemon's probe_images on
   the runs' recorded frames (one frame per 200 ms, the probe's min_dt_ms) with
   Keyframe_watch's settings and the rock spot's two references. 99.48-1 walked
   to the rock spot; 99.51-2 stopped at the wrong tree, where only the far
   reference fits; 99.54-1 passed the spot without stopping there. *)
open OUnit2
open Matchers
module G = Sv_rules.Keyframe_gate
module Dodge_sticks = Sv_walk.Dodge_sticks
module Walk = Sv_rules.Walk_args

let near_ref : G.reference =
  {
    image = "area-zero-rock-spot-ref-near.png";
    min_inliers = 40;
    scale = None;
    yaw_deg = None;
  }

let far_ref : G.reference =
  {
    image = "area-zero-rock-spot-ref-far.png";
    min_inliers = 30;
    scale = Some { low = 0.85; high = 1.15 };
    yaw_deg = None;
  }

(* Plan 99.55's to_rock_spot gate. *)
let gate : G.t = { references = [ near_ref; far_ref ]; frames = 2 }

let hit ?(dx = 0.) ?(scale = 1.) inliers : G.hit =
  { inliers; dx; dy = 0.; scale; rot = 0. }

let at_spot = [ hit 49 ~scale:1.08; hit 55 ~scale:1.09 ]
let decoy = [ hit 24; hit 50 ~scale:1.09 ]

let test_holds _ =
  assert_bool "at the spot" (G.holds gate at_spot);
  assert_bool "the near reference too few" (not (G.holds gate decoy));
  assert_bool "the far reference too near"
    (not (G.holds gate [ hit 49; hit 55 ~scale:1.3 ]));
  assert_bool "a fit missing" (not (G.holds gate [ hit 49 ]))

let test_yaw _ =
  (* 99.48-1 at the spot: the frame's centre 142 px left in the near reference
     at 640 wide, about 19 degrees left at the focal of 420 px. *)
  assert_that
    (G.yaw_deg (hit 49 ~dx:(-0.22133)))
    (float_equal ~epsilon:0.2 (-18.6))

let test_streak _ =
  let s = G.step gate G.no_streak at_spot in
  assert_bool "one reading is not enough" (not (G.reached gate s));
  let same = G.step gate s at_spot in
  assert_bool "the same reading again counts once" (not (G.reached gate same));
  let other = [ hit 47 ~scale:1.1; hit 54 ~scale:1.1 ] in
  assert_bool "two readings in a row" (G.reached gate (G.step gate s other));
  let broken = G.step gate (G.step gate s decoy) other in
  assert_bool "a miss between starts again" (not (G.reached gate broken))

let test_check _ =
  let refused t = Result.is_error (G.check t) in
  assert_bool "no reference" (refused { references = []; frames = 2 });
  assert_bool "no frames" (refused { gate with frames = 0 });
  assert_bool "a window upside down"
    (refused
       {
         gate with
         references =
           [ { far_ref with scale = Some { low = 1.2; high = 0.8 } } ];
       });
  assert_bool "the plan's gate" (Result.is_ok (G.check gate))

(* A batch played frame by frame (100 ms) against readings [read t]. *)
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

let batch_ms cs =
  List.fold_left
    (fun a (c : Wire.command) ->
      match c with Press { hold_ms; _ } -> a + hold_ms | _ -> a)
    0 cs

let fake ~read =
  let clock = ref 0. in
  let lines = ref [] in
  let race cs ~started ~turn =
    let start = !clock and total = float_of_int (batch_ms cs) in
    started start;
    let rec frames () =
      if !clock -. start >= total then None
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
            corridor = None;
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
      log = (fun l -> lines := l :: !lines);
    }
  in
  (steps, clock)

let failure_code = function
  | Error (c : Engine_run.Failure.cause) -> c.code
  | Ok () -> "ok"

(* The spot from 2 s: a new reading every 200 ms. *)
let spot_from_2s t =
  if t < 2000. then Some [ hit 3; hit 2 ]
  else
    let n = 40 + (int_of_float (t /. 200.) mod 7) in
    Some [ hit n ~scale:1.08; hit 50 ~scale:1.09 ]

let test_walk_stops _ =
  let steps, clock = fake ~read:spot_from_2s in
  assert_that
    (failure_code (Dodge_sticks.play steps ~keyframe:gate [ forward 8000 ]))
    (equal_to "ok");
  assert_bool "stopped on the second reading, not at the sticks' end"
    (!clock >= 2200. && !clock <= 2500.)

let test_walk_runs_out _ =
  let steps, _ = fake ~read:(fun t -> Some [ hit 24; hit (int_of_float t) ]) in
  assert_that
    (failure_code (Dodge_sticks.play steps ~keyframe:gate [ forward 3000 ]))
    (equal_to "keyframe_not_reached")

(* A replay's readings: each line's fits from its time on. *)
let replay name =
  let lines =
    In_channel.with_open_text
      ("keyframe_replays/rock-spot-" ^ name ^ ".jsonl")
      In_channel.input_lines
  in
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
    | _ -> hit 0
  in
  List.map
    (fun line ->
      let j = Yojson.Safe.from_string line in
      let t = num (Yojson.Safe.Util.member "t_ms" j) in
      let hits =
        match Yojson.Safe.Util.member "hits" j with
        | `List hs -> List.map hit_of hs
        | _ -> []
      in
      (t, hits))
    lines

let reading rows t =
  List.fold_left
    (fun got (at, hits) -> if at <= t then Some hits else got)
    None rows

let replayed name =
  let rows = replay name in
  let length = int_of_float (fst (List.nth rows (List.length rows - 1))) in
  let steps, clock = fake ~read:(reading rows) in
  let result = Dodge_sticks.play steps ~keyframe:gate [ forward length ] in
  (failure_code result, !clock)

let test_replay_rock_spot _ =
  let code, at = replayed "99.48-1" in
  assert_that code (equal_to "ok");
  (* Readings at 45.9 s (frame 557) and 46.1 s (frame 558) hold. *)
  assert_that at (float_equal ~epsilon:300. 46100.)

let test_replay_decoy _ =
  let code, _ = replayed "99.51-2" in
  assert_that code (equal_to "keyframe_not_reached")

let test_replay_passed_by _ =
  let code, _ = replayed "99.54-1" in
  assert_that code (equal_to "keyframe_not_reached")

let pose_steps readings =
  let clock = ref 0. and left = ref readings in
  ( {
      Sv_walk.Keyframe_pose.read_hits =
        (fun () ->
          clock := !clock +. 200.;
          match !left with
          | r :: rest ->
              left := rest;
              Some r
          | [] -> None);
      now = (fun () -> !clock);
      failed =
        (fun code detail ->
          { Engine_run.Failure.code; detail; repeats = false });
      log = ignore;
    },
    clock )

let pose_gate : G.t =
  {
    references =
      [
        { near_ref with yaw_deg = Some { low = -30.; high = -12. } };
        { far_ref with yaw_deg = Some { low = -5.; high = 20. } };
      ];
    frames = 1;
  }

let test_pose_holds _ =
  let steps, _ =
    pose_steps
      [
        decoy;
        [ hit 49 ~dx:(-0.2213) ~scale:1.08; hit 55 ~dx:0.099 ~scale:1.09 ];
      ]
  in
  assert_that
    (failure_code (Sv_walk.Keyframe_pose.check steps pose_gate))
    (equal_to "ok")

let test_pose_off _ =
  (* Facing 36 degrees right of the far reference: off, and the failure says
     by how much. *)
  let steps, _ =
    pose_steps
      (List.init 20 (fun i ->
           [ hit (45 + i) ~dx:(-0.2) ~scale:1.08; hit 50 ~dx:0.48 ~scale:1.0 ]))
  in
  match Sv_walk.Keyframe_pose.check steps pose_gate with
  | Error c ->
      assert_that c.code (equal_to "keyframe_pose_off");
      assert_bool c.detail
        (List.exists (fun w -> w = "36.2") (String.split_on_char ' ' c.detail))
  | Ok () -> assert_failure "a pose off its window passed"

let () =
  run_test_tt_main
    ("keyframe walk"
    >::: [
           "the gate holds at the spot only" >:: test_holds;
           "yaw from the shift" >:: test_yaw;
           "readings in a row" >:: test_streak;
           "bad gates refused" >:: test_check;
           "a walk stops on the gate" >:: test_walk_stops;
           "a walk that runs out fails" >:: test_walk_runs_out;
           "replay 99.48-1 stops at the rock spot" >:: test_replay_rock_spot;
           "replay 99.51-2 (wrong tree) never stops" >:: test_replay_decoy;
           "replay 99.54-1 never stops" >:: test_replay_passed_by;
           "the pose holds" >:: test_pose_holds;
           "a pose off its window fails with its yaw" >:: test_pose_off;
         ])
