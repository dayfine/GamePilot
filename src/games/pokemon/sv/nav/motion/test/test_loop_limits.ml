(* Sv_motion.Loop_limits: what the walk waits for on a console, and that the limits
   stand far enough apart for its delays. *)
open OUnit2
open Matchers
module Limits = Sv_motion.Loop_limits
module Delays = Sv_motion.Loop_delays

let ms = float_equal ~epsilon:0.
let more = gt (module Float_ord)
let on_console = Limits.of_delays Delays.on_console
let swap_ms = float_of_int Delays.on_console.swap_ms

let those_that_hold_the_swap _ =
  assert_that on_console.turn_ahead_s (ms 0.24);
  assert_that on_console.runs_out_ms (ms 1_000.)

let those_that_do_not _ =
  assert_that on_console.ahead_ms (ms 350.);
  assert_that on_console.latest_ms (ms 300.);
  assert_that on_console.taken_by_ms (ms 350.);
  assert_that on_console.oldest_ms (ms 3_000.);
  assert_that on_console.oldest_taken_ms (ms 3_500.);
  assert_that on_console.on_one_picture_ms (ms 4_000.)

let a_slower_swap_moves_them _ =
  let slower = Limits.of_delays { Delays.on_console with swap_ms = 260 } in
  assert_that slower.turn_ahead_s (ms 0.34);
  assert_that slower.runs_out_ms (ms 1_100.)

(* A way laid by a picture, taken, and run: each later than the one before. *)
let a_picture_ages_in_order _ =
  let { Limits.oldest_ms; latest_ms; oldest_taken_ms; on_one_picture_ms; _ } =
    on_console
  in
  assert_that oldest_taken_ms (more (oldest_ms +. latest_ms));
  assert_that on_one_picture_ms (more (oldest_taken_ms +. swap_ms))

let a_way_is_taken_or_dropped_before_the_next _ =
  assert_that on_console.taken_by_ms (more on_console.latest_ms)

let () =
  run_test_tt_main
    ("loop limits"
    >::: [
           "the swap in them" >:: those_that_hold_the_swap;
           "the fixed ones" >:: those_that_do_not;
           "a slower swap" >:: a_slower_swap_moves_them;
           "a picture's age" >:: a_picture_ages_in_order;
           "one way at a time" >:: a_way_is_taken_or_dropped_before_the_next;
         ])
