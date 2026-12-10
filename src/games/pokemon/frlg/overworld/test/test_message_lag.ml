(* A message part-way through an open running leg on the console: a Repel's
   "REPEL's effect wore off..." after the second step of a run west 8 on Four
   Island, its box seen 497 ms into the hold. The walker places the player by
   the message's delay (Walk_interrupts.message_delay_ms) and holds the rest:
   reckoned a tile short, the rest of the leg ran a tile past its end. *)

open OUnit2
open Matchers

let running_west n = Grid_walker.Leg_spec.make ~tile_ms:133 West n

let walked ~console =
  Grid_walker.Leg_timing.tiles_before_interrupt (running_west 8) ~elapsed_ms:497
    ~detection_delay_ms:
      (Frlg_overworld.Walk_interrupts.message_delay_ms ~console)
    ~remaining:8

let tiles n = equal_to ~printer:string_of_int n

let cases =
  [
    ( "the console's delay places the Repel's message after 2 tiles" >:: fun _ ->
      assert_that (walked ~console:true) (tiles 2) );
    ( "mGBA's delay on the console's message reckons 1 (the run's overshoot)"
    >:: fun _ -> assert_that (walked ~console:false) (tiles 1) );
  ]

let () = run_test_tt_main ("message_lag" >::: cases)
