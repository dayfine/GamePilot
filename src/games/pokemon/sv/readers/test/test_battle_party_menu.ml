(* Sv_readers.Battle_party_menu: detects slots 0..5 on the forced-switch party
   overlay when one slot is SV yellow and at least one other slot is solid SV
   dark navy, and rejects non-party screens.

   Fakes: [measurements_of_slots] builds synthetic [Wire.Color_stats] probe
   results standing in for the daemon's six [Box_color] probes. *)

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
      List.mapi
        (fun i v -> (Printf.sprintf "sv.battle_party_menu.%d" i, v))
        rows;
  }

let test_each_slot _ =
  for expected = 0 to 5 do
    let rows = List.init 6 (fun i -> if i = expected then yellow else navy) in
    assert_that
      (Battle_party_menu.read (measurements_of_slots rows))
      (is_some_and (equal_to ~printer:string_of_int expected))
  done

let test_small_party _ =
  assert_that
    (Battle_party_menu.read
       (measurements_of_slots [ navy; yellow; grass; grass; grass; grass ]))
    (is_some_and (equal_to ~printer:string_of_int 1))

let test_non_party_rejected _ =
  assert_that
    (Battle_party_menu.read
       (measurements_of_slots (List.init 6 (fun _ -> navy))))
    is_none;
  assert_that
    (Battle_party_menu.read
       (measurements_of_slots [ yellow; yellow; navy; navy; navy; navy ]))
    is_none;
  assert_that
    (Battle_party_menu.read { seq = 1; t_ms = 0.; probes = [] })
    is_none

let () =
  run_test_tt_main
    ("Sv_readers.Battle_party_menu"
    >::: [
           "detects slots 0 to 5" >:: test_each_slot;
           "accepts 2-Pokemon party" >:: test_small_party;
           "rejects non-party combinations" >:: test_non_party_rejected;
         ])
