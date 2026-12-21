(* Synthetic core.motion_flow@1 measurement frames testing Sv_walk.Visual_stall:
   probe creation, moving-frame reset, sustained stall trigger after stall_ms,
   and ignoring low-response correlation frames. *)
open OUnit2
open Matchers
module Vs = Sv_walk.Visual_stall

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let show_verdict = function
  | Vs.Moving -> "Moving"
  | Vs.Stalled ms -> Printf.sprintf "Stalled %d" ms

let mf ~speed ~response : Wire.probe_result =
  Wire.Motion_flow
    {
      dx = speed *. 0.05;
      dy = 0.;
      speed;
      div = 0.;
      response;
      coherence = 1.;
      dt_ms = 50.;
      cells = None;
    }

let frame t_ms l r : Effects.measurements =
  {
    seq = 1;
    t_ms;
    probes = [ ("sv.visual_stall.left", l); ("sv.visual_stall.right", r) ];
  }

let test_probes_created _ =
  assert_that
    (List.length (Vs.probes ~picture:native))
    (equal_to ~printer:string_of_int 2)

let test_moving_resets_stall _ =
  let still = mf ~speed:0.004 ~response:0.8 in
  let fast = mf ~speed:0.043 ~response:0.8 in
  let s = Vs.create () in
  let s, v1 = Vs.update s ~t_ms:100. (frame 100. still still) in
  assert_that v1 (equal_to ~printer:show_verdict Vs.Moving);
  let s, v2 = Vs.update s ~t_ms:600. (frame 600. still still) in
  assert_that v2 (equal_to ~printer:show_verdict Vs.Moving);
  let s, v3 = Vs.update s ~t_ms:700. (frame 700. fast fast) in
  assert_that v3 (equal_to ~printer:show_verdict Vs.Moving);
  let _, v4 = Vs.update s ~t_ms:1000. (frame 1000. still still) in
  assert_that v4 (equal_to ~printer:show_verdict Vs.Moving)

let test_sustained_stall_triggers _ =
  let still = mf ~speed:0.004 ~response:0.75 in
  let s = Vs.create () in
  let s, v1 = Vs.update s ~t_ms:1000. (frame 1000. still still) in
  assert_that v1 (equal_to ~printer:show_verdict Vs.Moving);
  let _, v2 = Vs.update s ~t_ms:5050. (frame 5050. still still) in
  assert_that v2 (equal_to ~printer:show_verdict (Vs.Stalled 4050))

let test_weak_response_ignored _ =
  let weak = mf ~speed:0. ~response:0.1 in
  let s = Vs.create () in
  let s, _ = Vs.update s ~t_ms:0. (frame 0. weak weak) in
  let _, v = Vs.update s ~t_ms:5000. (frame 5000. weak weak) in
  assert_that v (equal_to ~printer:show_verdict Vs.Moving)

let () =
  run_test_tt_main
    ("Visual_stall"
    >::: [
           "probes_created" >:: test_probes_created;
           "moving_resets_stall" >:: test_moving_resets_stall;
           "sustained_stall_triggers" >:: test_sustained_stall_triggers;
           "weak_response_ignored" >:: test_weak_response_ignored;
         ])
