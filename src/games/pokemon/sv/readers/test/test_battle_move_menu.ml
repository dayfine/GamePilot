(* Sv_readers.Battle_move_menu: detects slots 0..3 when one row is SV yellow
   and at least one other row is solid SV dark navy (supporting 2- to 4-move
   sets), and rejects non-move screens.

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

let measurements_of_slots rows : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      List.mapi (fun i v -> (Printf.sprintf "sv.battle_move_menu.%d" i, v)) rows;
  }

let test_each_slot _ =
  for expected = 0 to 3 do
    let rows = List.init 4 (fun i -> if i = expected then yellow else navy) in
    assert_that
      (Battle_move_menu.read (measurements_of_slots rows))
      (is_some_and (equal_to ~printer:string_of_int expected))
  done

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

let () =
  run_test_tt_main
    ("Sv_readers.Battle_move_menu"
    >::: [
           "detects slots 0 to 3" >:: test_each_slot;
           "accepts 2-move partial list" >:: test_partial_moveset;
           "rejects non-move combinations" >:: test_non_move_rejected;
         ])
