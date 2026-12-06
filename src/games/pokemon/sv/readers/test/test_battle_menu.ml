(* Sv_readers.Battle_menu: detects slots 0..3 (Battle, Pokémon, Bag, Run) when
   exactly one row has SV yellow and the other three have solid SV dark navy,
   and returns None on non-battle screens (all dark, two yellow, missing probe).

   Fakes: [measurements_of_slots] builds synthetic [Wire.Color_stats] probe
   results from measured console A RGB/stddev values (Violet, 2026-12-01, wild
   Tarountula), standing in for the daemon's four [Box_color] probes. *)

open OUnit2
open Matchers
open Sv_readers

let stats (r, g, b) sd : Wire.probe_result =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = sd; g = sd; b = sd } }

let yellow = stats (251.8, 210.6, 3.5) 5.0
let navy = stats (40.6, 63.3, 81.5) 1.5
let textured_navy = stats (40.7, 59.4, 74.8) 13.5
let grass = stats (90.0, 175.0, 60.0) 15.0

(* The rows over the Asado Desert's sand (02.29, console A, 2026-12-06). *)
let sand_navy = stats (78.1, 86.3, 94.1) 1.2

(* Katy's Gym floor: green under red, not a row. *)
let gym_grey = stats (76.0, 68.0, 77.0) 1.5

let measurements_of_slots rows : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      List.mapi (fun i v -> (Printf.sprintf "sv.battle_menu.%d" i, v)) rows;
  }

let test_each_slot _ =
  for expected = 0 to 3 do
    let rows = List.init 4 (fun i -> if i = expected then yellow else navy) in
    assert_that
      (Battle_menu.read (measurements_of_slots rows))
      (is_some_and (equal_to ~printer:string_of_int expected))
  done

let test_non_battle_rejected _ =
  assert_that
    (Battle_menu.read (measurements_of_slots [ navy; navy; navy; navy ]))
    is_none;
  assert_that
    (Battle_menu.read (measurements_of_slots [ yellow; yellow; navy; navy ]))
    is_none;
  assert_that
    (Battle_menu.read (measurements_of_slots [ yellow; grass; navy; navy ]))
    is_none;
  assert_that (Battle_menu.read { seq = 1; t_ms = 0.; probes = [] }) is_none

let test_textured_navy_accepted _ =
  assert_that
    (Battle_menu.read
       (measurements_of_slots [ yellow; textured_navy; navy; navy ]))
    (is_some_and (equal_to ~printer:string_of_int 0))

let test_rows_over_sand _ =
  assert_that
    (Battle_menu.read
       (measurements_of_slots [ yellow; sand_navy; sand_navy; sand_navy ]))
    (is_some_and (equal_to ~printer:string_of_int 0))

let test_gym_floor_rejected _ =
  assert_that
    (Battle_menu.read
       (measurements_of_slots [ yellow; gym_grey; gym_grey; gym_grey ]))
    is_none

let () =
  run_test_tt_main
    ("Sv_readers.Battle_menu"
    >::: [
           "detects slots 0 to 3" >:: test_each_slot;
           "rows over the desert's sand" >:: test_rows_over_sand;
           "Katy's Gym floor is no row" >:: test_gym_floor_rejected;
           "accepts semi-transparent navy over bright background"
           >:: test_textured_navy_accepted;
           "rejects non-battle combinations" >:: test_non_battle_rejected;
         ])
