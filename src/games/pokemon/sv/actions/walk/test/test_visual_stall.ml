(* Visual_stall: dual lower-ground motion-flow stall detection (moving resets
   the window, sustained near-zero flow triggers Stalled after stall_ms,
   low-response frames reset the window). Fakes: [mf] and [frame] stand in for
   the daemon's [core.motion_flow@1] left/right ground probe readings on each
   frame. *)

open OUnit2
open Matchers
module Vs = Sv_walk.Visual_stall

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let mf ?(dt_ms = 200.) ~speed ~response () : Wire.probe_result =
  Wire.Motion_flow
    {
      dx = speed *. 0.05;
      dy = 0.;
      speed;
      div = 0.;
      response;
      coherence = 1.;
      dt_ms;
      cells = None;
    }

let frame t_ms l r : Effects.measurements =
  {
    seq = 1;
    t_ms;
    probes = [ ("sv.visual_stall.left", l); ("sv.visual_stall.right", r) ];
  }

let test_probes_created _ =
  assert_equal 2 (List.length (Vs.probes ~picture:native))

let test_moving_resets_stall _ =
  let still = mf ~speed:0.002 ~response:0.8 () in
  let fast = mf ~speed:0.043 ~response:0.8 () in
  let s = Vs.create () in
  let s, v1 = Vs.update s ~t_ms:100. (frame 100. still still) in
  assert_equal Vs.Moving v1;
  let s, v2 = Vs.update s ~t_ms:600. (frame 600. still still) in
  assert_equal Vs.Moving v2;
  let s, v3 = Vs.update s ~t_ms:700. (frame 700. fast fast) in
  assert_equal Vs.Moving v3;
  let _, v4 = Vs.update s ~t_ms:1000. (frame 1000. still still) in
  assert_equal Vs.Moving v4

let test_sustained_stall_triggers _ =
  let still = mf ~speed:0.002 ~response:0.75 () in
  let s = Vs.create () in
  let s, v1 = Vs.update s ~t_ms:1000. (frame 1000. still still) in
  assert_equal Vs.Moving v1;
  let _, v2 = Vs.update s ~t_ms:2050. (frame 2050. still still) in
  assert_equal (Vs.Stalled 1050) v2

let test_weak_response_ignored _ =
  let weak = mf ~speed:0. ~response:0.1 () in
  let s = Vs.create () in
  let s, _ = Vs.update s ~t_ms:0. (frame 0. weak weak) in
  let _, v = Vs.update s ~t_ms:3000. (frame 3000. weak weak) in
  assert_equal Vs.Moving v

(* Regression for testing-4: at 30 fps (dt_ms=32), moving grass shifts ~0.007
   picture widths per frame (= 0.22 widths/s) and must never count as still. *)
let test_30fps_moving_grass_not_stalled _ =
  let grass_30fps = mf ~dt_ms:32. ~speed:0.0068 ~response:0.65 () in
  let s = Vs.create () in
  let s, _ = Vs.update s ~t_ms:0. (frame 0. grass_30fps grass_30fps) in
  let _, v = Vs.update s ~t_ms:2500. (frame 2500. grass_30fps grass_30fps) in
  assert_equal Vs.Moving v

(* Regression for 2026-12-22 testing-5: smooth sunlit grass yields low-texture
   response 0.39..0.59 on both bands while running; real stalls lock >= 0.62. *)
let test_sunlit_grass_low_peak_not_stalled _ =
  let left = mf ~dt_ms:200. ~speed:0.0025 ~response:0.55 () in
  let right = mf ~dt_ms:200. ~speed:0.0030 ~response:0.47 () in
  let s = Vs.create () in
  let s, _ = Vs.update s ~t_ms:0. (frame 0. left right) in
  let _, v = Vs.update s ~t_ms:1500. (frame 1500. left right) in
  assert_equal Vs.Moving v

(* Regression for 2026-12-22 testing-8: running through sunlit big-tree-gap
   locks one band (0.74) while the other band stays blurry/moving (0.33, 0.035/s). *)
let test_one_band_moving_grass_not_stalled _ =
  let left = mf ~dt_ms:200. ~speed:0.0024 ~response:0.74 () in
  let right = mf ~dt_ms:200. ~speed:0.0050 ~response:0.34 () in
  let s = Vs.create () in
  let s, _ = Vs.update s ~t_ms:0. (frame 0. left right) in
  let _, v = Vs.update s ~t_ms:1500. (frame 1500. left right) in
  assert_equal Vs.Moving v

let is_verdict =
  equal_to ~printer:(function
    | Vs.Moving -> "moving"
    | Stalled ms -> Printf.sprintf "stalled %d ms" ms)

(* Running over dark grass with a friend's subtitles over the left band: the
   subtitles locked, the grass weak. *)
let test_dark_grass_under_subtitles_not_stalled _ =
  let left = mf ~dt_ms:200. ~speed:0.0001 ~response:0.95 () in
  let right = mf ~dt_ms:200. ~speed:0.0002 ~response:0.57 () in
  let s = Vs.create () in
  let s, _ = Vs.update s ~t_ms:0. (frame 0. left right) in
  let _, v = Vs.update s ~t_ms:1500. (frame 1500. left right) in
  assert_that v (is_verdict Vs.Moving)

let locked : Vs.band = { speed_per_s = 0.0001; response = 0.95 }
let both : Vs.bands = { left = Some locked; right = Some locked }

(* New sticks start the probes anew: the first pictures have no reading. *)
let test_a_moment_without_a_reading_says_nothing _ =
  let after_a_gap ms =
    let s, _ = Vs.judge (Vs.create ()) ~t_ms:0. both in
    let s, _ = Vs.judge s ~t_ms:ms Vs.unread in
    snd (Vs.judge s ~t_ms:1200. both)
  in
  assert_that (after_a_gap 500.) (is_verdict (Vs.Stalled 1200));
  assert_that (after_a_gap 700.) (is_verdict Vs.Moving)

let () =
  run_test_tt_main
    ("Visual_stall"
    >::: [
           "probes_created" >:: test_probes_created;
           "moving_resets_stall" >:: test_moving_resets_stall;
           "sustained_stall_triggers" >:: test_sustained_stall_triggers;
           "weak_response_ignored" >:: test_weak_response_ignored;
           "30fps_moving_grass_not_stalled"
           >:: test_30fps_moving_grass_not_stalled;
           "sunlit_grass_low_peak_not_stalled"
           >:: test_sunlit_grass_low_peak_not_stalled;
           "one_band_moving_grass_not_stalled"
           >:: test_one_band_moving_grass_not_stalled;
           "dark_grass_under_subtitles_not_stalled"
           >:: test_dark_grass_under_subtitles_not_stalled;
           "a_moment_without_a_reading_says_nothing"
           >:: test_a_moment_without_a_reading_says_nothing;
         ])
