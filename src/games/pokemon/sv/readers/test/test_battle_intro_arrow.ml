(* Sv_readers.Battle_intro_arrow: the battle intro's boxless line shows when
   its arrow's box is a few percent white, and not on a dark or empty box.

   Fakes: [at] builds the daemon's colour-count result for the arrow's box. *)

open OUnit2
open Matchers
open Sv_readers

let at fraction : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      [
        ( "sv.battle_intro_arrow",
          Wire.Color_count
            { fraction; mean = Some { r = 250.; g = 250.; b = 250. } } );
      ];
  }

let test_arrow_shown _ =
  assert_that (Battle_intro_arrow.shown (at 0.10)) (equal_to true)

let test_no_arrow _ =
  assert_that (Battle_intro_arrow.shown (at 0.0)) (equal_to false);
  assert_that (Battle_intro_arrow.shown (at 0.02)) (equal_to false);
  assert_that
    (Battle_intro_arrow.shown { seq = 1; t_ms = 0.; probes = [] })
    (equal_to false)

let () =
  run_test_tt_main
    ("Sv_readers.Battle_intro_arrow"
    >::: [
           "an arrow's white share shows" >:: test_arrow_shown;
           "no white, little white or no probe: not shown" >:: test_no_arrow;
         ])
