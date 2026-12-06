(* Sv_readers.Battle_party_health on the bar colours of console A's Violet send-in
   after the welcome double battle's faints (2026-12-05): Crocalor fainted on a
   navy card, Fletchling fainted on the highlighted card, Ralts at full HP.
   [bars] stands in for the daemon's per-row [Color_stats] readings of each
   row's HP-bar strip ([sv.battle_party_hp.<slot>]): one colour per row, top
   row first, with a small even spread. *)

open OUnit2
open Matchers
open Sv_readers

let bars colours : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes =
      List.mapi
        (fun slot (r, g, b) ->
          ( Printf.sprintf "sv.battle_party_hp.%d" slot,
            Wire.Color_stats
              { mean = { r; g; b }; stddev = { r = 3.; g = 3.; b = 3. } } ))
        colours;
  }

let welcome = bars [ (26., 51., 78.); (83., 86., 51.); (34., 222., 31.) ]

let test_fainted_and_able _ =
  assert_that
    (List.map (Battle_party_health.able welcome) [ 0; 1; 2; 3 ])
    (equal_to [ false; false; true; false ])

let test_low_hp_colours _ =
  let low = bars [ (250., 200., 0.); (240., 60., 40.) ] in
  assert_that
    (List.map (Battle_party_health.able low) [ 0; 1 ])
    (equal_to [ true; true ])

let () =
  run_test_tt_main
    ("Sv_readers.Battle_party_health"
    >::: [
           "fainted rows are not able, a green bar is" >:: test_fainted_and_able;
           "yellow and red fills are able" >:: test_low_hp_colours;
         ])
