(* Sv_readers.Battle_move_menu: detects slots 0..3 when one row is SV yellow
   and at least one other row is solid SV dark navy (supporting 2- to 4-move
   sets), or no row is yellow and one PP pill is red (the cursor on a move
   with 0 PP), and rejects non-move screens.

   Fakes: [measurements_of_slots] builds synthetic [Wire.Color_stats] probe
   results standing in for the daemon's four [Box_color] probes. *)

open OUnit2
open Matchers
open Sv_readers

let stats (r, g, b) sd : Wire.probe_result =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = sd; g = sd; b = sd } }

let yellow = stats (245.0, 205.0, 10.0) 5.0
let navy = stats (40.0, 62.0, 82.0) 2.0
let grass = stats (95.0, 170.0, 65.0) 18.0

(* An unselected row over the bright Blueberry court (double battle, console
   A, 2026-12-05): the translucent navy lets the floor through. *)
let court_navy = stats (69.0, 101.0, 119.0) 6.5

(* Katy's Gym floor: as dark as the rows over sand but textured (its least
   textured sample in the menu column, 02.08 testing-34, 2026-12-03). Not a
   row. *)
let gym_grey =
  Wire.Color_stats
    {
      mean = { r = 76.0; g = 68.0; b = 77.0 };
      stddev = { r = 6.3; g = 7.2; b = 8.1 };
    }

(* The rows over Katy's floor as a menu flashes out after A: tinted floor
   under a white-flashing selected row. Not read. *)
let flash_yellow =
  Wire.Color_stats
    {
      mean = { r = 255.0; g = 248.0; b = 46.0 };
      stddev = { r = 0.2; g = 4.6; b = 13.6 };
    }

let floor_row = stats (82.0, 61.0, 63.0) 1.5

(* The move rows over South Province (Area Three)'s orange sand (04.01
   testing-5, Scarlet, 2026-12-07): grey, no blue left. *)
let sand_row = stats (86.4, 75.6, 71.9) 1.0

(* The court's rows at their brightest, as the menu fades in. *)
let court_bright = stats (114.0, 133.0, 143.0) 1.0

let measurements_of_slots rows : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      List.mapi (fun i v -> (Printf.sprintf "sv.battle_move_menu.%d" i, v)) rows;
  }

(* Clive's battle (05.01 testing-3, Scarlet, 2026-12-07): the cursor on a
   move with 0 PP. Its row greyed, not yellow; its PP pill dark red with red
   digits. The other pills dark with white digits. *)
let greyed_row = stats (49.1, 70.6, 65.1) 2.5

let red_pill =
  Wire.Color_stats
    {
      mean = { r = 151.2; g = 69.1; b = 67.3 };
      stddev = { r = 64.8; g = 16.7; b = 14.1 };
    }

let white_pill =
  Wire.Color_stats
    {
      mean = { r = 138.5; g = 154.5; b = 159.2 };
      stddev = { r = 89.7; g = 81.2; b = 78.3 };
    }

let with_pills rows pills : Effects.measurements =
  let m = measurements_of_slots rows in
  {
    m with
    probes =
      m.probes
      @ List.mapi
          (fun i v -> (Printf.sprintf "sv.battle_move_menu.pp.%d" i, v))
          pills;
  }

let test_each_slot _ =
  for expected = 0 to 3 do
    let rows = List.init 4 (fun i -> if i = expected then yellow else navy) in
    assert_that
      (Battle_move_menu.read (measurements_of_slots rows))
      (is_some_and (equal_to ~printer:string_of_int expected))
  done

let test_bright_court _ =
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ yellow; court_navy; court_navy; court_navy ]))
    (is_some_and (equal_to ~printer:string_of_int 0));
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ court_bright; yellow; court_bright; navy ]))
    (is_some_and (equal_to ~printer:string_of_int 1))

let test_gym_grey_rejected _ =
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ yellow; gym_grey; gym_grey; gym_grey ]))
    is_none

let test_flash_over_floor_rejected _ =
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ flash_yellow; floor_row; floor_row; floor_row ]))
    is_none

let test_rows_over_orange_sand _ =
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ yellow; sand_row; sand_row; sand_row ]))
    (is_some_and (equal_to ~printer:string_of_int 0));
  (* Slot 0 lies on the floor above the action menu: a grey slot 0 is not
     taken for a row. *)
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ sand_row; yellow; sand_row; sand_row ]))
    is_none

let test_partial_moveset _ =
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ yellow; navy; grass; grass ]))
    (is_some_and (equal_to ~printer:string_of_int 0))

let test_non_move_rejected _ =
  assert_that
    (Battle_move_menu.read (measurements_of_slots [ navy; navy; navy; navy ]))
    is_none;
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ yellow; yellow; navy; navy ]))
    is_none;
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ yellow; grass; grass; grass ]))
    is_none;
  assert_that
    (Battle_move_menu.read
       (measurements_of_slots [ grass; yellow; navy; navy ]))
    is_none;
  assert_that
    (Battle_move_menu.read { seq = 1; t_ms = 0.; probes = [] })
    is_none

let test_zero_pp_cursor _ =
  let clive_pills = [ red_pill; white_pill; white_pill; white_pill ] in
  assert_that
    (Battle_move_menu.read
       (with_pills [ greyed_row; navy; navy; navy ] clive_pills))
    (is_some_and (equal_to ~printer:string_of_int 0));
  assert_that
    (Battle_move_menu.read
       (with_pills
          [ navy; navy; greyed_row; navy ]
          [ white_pill; white_pill; red_pill; white_pill ]))
    (is_some_and (equal_to ~printer:string_of_int 2));
  (* The cursor moved off it: the yellow row is the cursor. *)
  assert_that
    (Battle_move_menu.read
       (with_pills [ greyed_row; yellow; navy; navy ] clive_pills))
    (is_some_and (equal_to ~printer:string_of_int 1))

let test_zero_pp_rejected _ =
  (* Two moves with 0 PP: the cursor could be on either. *)
  assert_that
    (Battle_move_menu.read
       (with_pills
          [ greyed_row; navy; navy; navy ]
          [ red_pill; red_pill; white_pill; white_pill ]))
    is_none;
  (* No pill red: no menu without a yellow row. *)
  assert_that
    (Battle_move_menu.read
       (with_pills
          [ greyed_row; navy; navy; navy ]
          [ white_pill; white_pill; white_pill; white_pill ]))
    is_none;
  (* A red patch where a pill would be, over rows that are not rows. *)
  assert_that
    (Battle_move_menu.read
       (with_pills
          [ navy; grass; grass; grass ]
          [ red_pill; white_pill; white_pill; white_pill ]))
    is_none;
  (* An orange icon (a summary page's, 02.33 testing-1): green and blue
     apart. *)
  assert_that
    (Battle_move_menu.read
       (with_pills [ navy; navy; navy; navy ]
          [
            white_pill;
            white_pill;
            white_pill;
            Wire.Color_stats
              {
                mean = { r = 187.0; g = 88.0; b = 25.0 };
                stddev = { r = 40.0; g = 9.0; b = 20.0 };
              };
          ]))
    is_none

let () =
  run_test_tt_main
    ("Sv_readers.Battle_move_menu"
    >::: [
           "detects slots 0 to 3" >:: test_each_slot;
           "reads translucent rows over the bright court" >:: test_bright_court;
           "rejects the Gym's grey-red floor as rows" >:: test_gym_grey_rejected;
           "a menu flashing out over Katy's floor is not read"
           >:: test_flash_over_floor_rejected;
           "grey rows over the orange sand" >:: test_rows_over_orange_sand;
           "accepts 2-move partial list" >:: test_partial_moveset;
           "rejects non-move combinations" >:: test_non_move_rejected;
           "the cursor on a move with 0 PP" >:: test_zero_pp_cursor;
           "red pills that are no 0-PP cursor" >:: test_zero_pp_rejected;
         ])
