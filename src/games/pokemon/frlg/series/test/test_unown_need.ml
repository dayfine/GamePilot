(* Unown_need: which stored Unown a census counts, by the slot each is in. *)

open OUnit2
open Matchers
open Frlg_series
module E = Frlg_actions.Box_census_steps

let mon box position species : E.entry =
  {
    box;
    walked = box - 1;
    slot = position;
    position;
    species = Some species;
    shiny = Some true;
  }

let a = mon 5 27 "unown"
let c = mon 7 6 "unown"
let unplaced = mon 1 0 "unown"
let ekans = mon 8 22 "ekans"
let places entries = List.map (fun (e : E.entry) -> (e.box, e.position)) entries

let counted ?letter entries =
  let options =
    Option.fold ~none:Run_options.none
      ~some:(Run_options.set Run_options.none "letter")
      letter
  in
  Result.map places (Unown_need.counted ~options entries)

let counts name ?letter entries want =
  name >:: fun _ ->
  assert_that (counted ?letter entries)
    (is_ok_and_holds (equal_to (places want)))

let cases =
  [
    counts "with A stored, C is still wanted" ~letter:"c" [ a; ekans ] [ ekans ];
    counts "C in its slot counts as C" ~letter:"c" [ a; c; ekans ] [ c; ekans ];
    counts "an Unown outside the letter slots is no sure C" ~letter:"c"
      [ unplaced ] [];
    counts "without a letter the living dex wants the A" [ c; ekans ] [ ekans ];
    counts "without a letter the A counts, and one of unknown letter"
      [ a; unplaced ] [ a; unplaced ];
  ]

let () = run_test_tt_main ("unown need" >::: cases)
