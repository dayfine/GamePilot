(* Sv_readers.Wild_ball_button: the wild ball button's X shows when its
   search scores near 0 (wild menus 0.006 at most, colour shifts included), and
   not at the scores of trainer and Titan menus (0.12 up) or other games'
   frames (0.065 up), nor with no probe.

   Fakes: [at] builds the daemon's template-match result for the X's search. *)

open OUnit2
open Matchers
open Sv_readers

let at score : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      [
        ( "sv.wild_ball_button",
          Wire.Template_match { score; x = 0.49; y = 0.86 } );
      ];
  }

let test_wild_menu _ =
  assert_that (Wild_ball_button.shown (at 0.0)) (equal_to true);
  assert_that (Wild_ball_button.shown (at 0.006)) (equal_to true)

let test_other_menus _ =
  assert_that (Wild_ball_button.shown (at 0.065)) (equal_to false);
  assert_that (Wild_ball_button.shown (at 0.13)) (equal_to false);
  assert_that
    (Wild_ball_button.shown { seq = 1; t_ms = 0.; probes = [] })
    (equal_to false)

let () =
  run_test_tt_main
    ("Sv_readers.Wild_ball_button"
    >::: [
           "a wild menu's X shows" >:: test_wild_menu;
           "trainer, Titan or other games' scores, or no probe: not shown"
           >:: test_other_menus;
         ])
