(* Unit tests for [Motion_flow.Grace_clock] using synthetic frame timestamps
   (no daemon or probe readings needed). *)

open OUnit2
open Matchers
open Motion_flow
module GC = Grace_clock

let eps = 1e-6
let near want = float_equal ~epsilon:eps want

let is_grace =
  matching ~msg:"Grace"
    (function GC.Grace -> Some () | _ -> None)
    (equal_to ())

let is_elapsed want =
  matching ~msg:"Elapsed"
    (function GC.Elapsed dt_ms -> Some dt_ms | _ -> None)
    (near want)

let run_ticks ~grace_ms timestamps =
  let clock, rev =
    List.fold_left
      (fun (clock, acc) t_ms ->
        let clock, tick = GC.step clock ~t_ms in
        (clock, tick :: acc))
      (GC.create ~grace_ms, [])
      timestamps
  in
  (clock, List.rev rev)

let test_grace_gating_and_no_leak _ =
  (* Grace ends at t = 1150. Frame at 1200 gets 50 ms, not 100 ms from 1100. *)
  let _, ticks = run_ticks ~grace_ms:150.0 [ 1000.0; 1100.0; 1200.0; 1400.0 ] in
  assert_that ticks
    (elements_are [ is_grace; is_grace; is_elapsed 50.0; is_elapsed 200.0 ])

let test_zero_grace_is_immediately_active _ =
  let _, ticks = run_ticks ~grace_ms:0.0 [ 100.0; 120.0; 170.0 ] in
  assert_that ticks
    (elements_are [ is_elapsed 0.0; is_elapsed 20.0; is_elapsed 50.0 ])

let test_non_monotonic_timestamp_clamps_to_zero _ =
  let _, ticks = run_ticks ~grace_ms:0.0 [ 100.0; 150.0; 140.0; 160.0 ] in
  assert_that ticks
    (elements_are
       [ is_elapsed 0.0; is_elapsed 50.0; is_elapsed 0.0; is_elapsed 20.0 ])

let test_reset_restarts_grace_window _ =
  let clock, _ = run_ticks ~grace_ms:100.0 [ 0.0; 100.0; 200.0 ] in
  let clock = GC.reset clock in
  let clock, tick1 = GC.step clock ~t_ms:500.0 in
  let _, tick2 = GC.step clock ~t_ms:625.0 in
  assert_that tick1 is_grace;
  assert_that tick2 (is_elapsed 25.0)

let () =
  run_test_tt_main
    ("motion_flow_grace_clock"
    >::: [
           "grace gating and no leak" >:: test_grace_gating_and_no_leak;
           "zero grace is immediately active"
           >:: test_zero_grace_is_immediately_active;
           "non-monotonic timestamp clamps to zero"
           >:: test_non_monotonic_timestamp_clamps_to_zero;
           "reset restarts grace window" >:: test_reset_restarts_grace_window;
         ])
