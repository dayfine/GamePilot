(* Sv_readers.Battle_hp: classifies green HP as healthy (false), yellow/red/
   sliver HP as low (true), and a missing probe as false.

   Fakes: [frame_with] constructs synthetic [Wire.Color_stats] probe results
   standing in for the daemon's [sv.battle_hp_left] box probe. *)

open OUnit2
open Matchers
open Sv_readers

let stats (r, g, b) : Wire.probe_result =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = 2.; g = 2.; b = 2. } }

let frame_with rgb : Wire.frame =
  { seq = 1; t_ms = 0.; probes = [ ("sv.battle_hp_left", stats rgb) ] }

let empty_frame : Wire.frame = { seq = 1; t_ms = 0.; probes = [] }

let test_hp_colors _ =
  assert_that
    (Battle_hp.is_low (frame_with (39., 215., 36.)))
    (equal_to ~printer:string_of_bool false);
  assert_that
    (Battle_hp.is_low (frame_with (247., 153., 11.)))
    (equal_to ~printer:string_of_bool true);
  assert_that
    (Battle_hp.is_low (frame_with (169., 74., 83.)))
    (equal_to ~printer:string_of_bool true);
  assert_that
    (Battle_hp.is_low (frame_with (89., 60., 79.)))
    (equal_to ~printer:string_of_bool true);
  assert_that
    (Battle_hp.is_low empty_frame)
    (equal_to ~printer:string_of_bool false)

let () =
  run_test_tt_main
    ("Sv_readers.Battle_hp"
    >::: [
           "classifies green, yellow, red, sliver, and missing"
           >:: test_hp_colors;
         ])
