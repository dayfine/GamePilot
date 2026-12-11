(* A message part-way through an open running leg: a Repel's "REPEL's effect
   wore off..." after the second step of a run west 8 on Four Island, its box
   seen 497 ms into the hold on the console; and after the 13th step of a run
   north 37 over Nugget Bridge, seen 1892 ms into the hold on mGBA, and after
   the sixth of an east 6 in Cerulean Cave B1F, seen 887 ms in. The walker places the player by
   the message's delay (Walk_interrupts.message_delay_ms) and holds the rest:
   reckoned a tile short, the rest of the leg ran a tile past its end. *)

open OUnit2
open Matchers

let running d n = Grid_walker.Leg_spec.make ~tile_ms:133 d n

let walked ~console ~elapsed_ms d n =
  Grid_walker.Leg_timing.tiles_before_interrupt (running d n) ~elapsed_ms
    ~detection_delay_ms:
      (Frlg_overworld.Walk_interrupts.message_delay_ms ~console)
    ~remaining:n

let tiles n = equal_to ~printer:string_of_int n

let cases =
  [
    ( "the console's delay places the Repel's message after 2 tiles" >:: fun _ ->
      assert_that (walked ~console:true ~elapsed_ms:497 West 8) (tiles 2) );
    ( "mGBA's delay places the Repel's message on Nugget Bridge after 13 tiles"
    >:: fun _ ->
      assert_that (walked ~console:false ~elapsed_ms:1892 North 37) (tiles 13)
    );
    ( "mGBA's delay places the Repel's message in Cerulean Cave after 6 tiles"
    >:: fun _ ->
      assert_that (walked ~console:false ~elapsed_ms:887 East 6) (tiles 6) );
  ]

let () = run_test_tt_main ("message_lag" >::: cases)
