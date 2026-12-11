(* Level_change on Ruin Valley (pret pokefirered SixIsland_RuinValley's
   map.bin): its grass (elevation 3) meets its plateau (5) on rows 9 and 10
   with no wall between, and the stairs (27, 30) and (28, 30) (elevation 0)
   join the plateau to the floor below. A step between levels goes nowhere in
   the game (IsElevationMismatchAt), so the planner takes none. *)

open OUnit2
open Matchers
open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module Steps = Frlg_overworld.Frlg_steps

let w = mgba_world [ "SixIsland_RuinValley" ]
let rv x y = place w "SixIsland_RuinValley" x y

let press_text from d =
  match Steps.press w from d with
  | Some step -> place_text w step.next
  | None -> "none"

let text = equal_to ~printer:Fun.id

let tests =
  [
    ( "grass to plateau: no step" >:: fun _ ->
      assert_that (press_text (rv 32 9) Direction.South) (text "none") );
    ( "plateau to grass: no step" >:: fun _ ->
      assert_that (press_text (rv 32 10) Direction.North) (text "none") );
    ( "along the grass: a step" >:: fun _ ->
      assert_that
        (press_text (rv 32 9) Direction.West)
        (text "SixIsland_RuinValley (31, 9)") );
    ( "onto the stairs from the plateau: a step" >:: fun _ ->
      assert_that
        (press_text (rv 27 29) Direction.South)
        (text "SixIsland_RuinValley (27, 30)") );
    ( "off the stairs to the floor below: a step" >:: fun _ ->
      assert_that
        (press_text (rv 27 30) Direction.South)
        (text "SixIsland_RuinValley (27, 31)") );
  ]

let () = run_test_tt_main ("level_change" >::: tests)
