(* Sv_readers.Battle_status_card: detects the battle Check Status (Y) overlay
   from its top dark-navy header and bottom bright-yellow footer, and selects
   the highest-scoring species sprite template above the NCC threshold.

   Fakes: builds synthetic [Wire.Color_stats] and [Wire.Template_ncc] results
   from measured console A Scarlet values (2026-12-02, wild Fidough vs battle
   menu and overworld frames), standing in for the daemon's probes. *)

open OUnit2
open Matchers
open Sv_readers

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let targets : Battle_status_card.target list =
  [
    { name = "fidough"; template = "sv.species.fidough" };
    { name = "fletchling"; template = "sv.species.fletchling" };
    { name = "ralts"; template = "sv.species.ralts" };
  ]

let stats (r, g, b) (sr, sg, sb) : Wire.probe_result =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = sr; g = sg; b = sb } }

let top_navy = stats (35.9, 52.1, 66.1) (19.0, 12.9, 11.0)
let bot_yellow = stats (255.0, 228.6, 2.8) (0.0, 2.7, 16.5)
let battle_top = stats (122.8, 89.9, 55.3) (49.5, 25.6, 12.2)
let battle_bot = stats (157.2, 134.4, 116.1) (69.2, 52.7, 40.4)

let ncc score : Wire.probe_result =
  Wire.Template_ncc { score; x = 0.46; y = 0.23 }

let m_of probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let test_probes_count _ =
  (* 2 Box_color probes + 3 Template_ncc probes = 5 *)
  assert_that
    (List.length (Battle_status_card.probes ~picture ~targets))
    (equal_to 5)

let test_open_and_match_fidough _ =
  let m =
    m_of
      [
        ("sv.battle_status_card.top", top_navy);
        ("sv.battle_status_card.bottom", bot_yellow);
        ("sv.battle_status_card.species.fidough", ncc 0.9104);
        ("sv.battle_status_card.species.fletchling", ncc 0.3836);
        ("sv.battle_status_card.species.ralts", ncc 0.3937);
      ]
  in
  assert_that (Battle_status_card.is_open m) (equal_to true);
  assert_that
    (Battle_status_card.match_target m targets)
    (is_some_and (equal_to ("fidough", 0.9104)))

let test_rejects_closed_or_below_threshold _ =
  let closed =
    m_of
      [
        ("sv.battle_status_card.top", battle_top);
        ("sv.battle_status_card.bottom", battle_bot);
        ("sv.battle_status_card.species.fidough", ncc 0.95);
      ]
  in
  let no_match =
    m_of
      [
        ("sv.battle_status_card.top", top_navy);
        ("sv.battle_status_card.bottom", bot_yellow);
        ("sv.battle_status_card.species.fidough", ncc 0.55);
        ("sv.battle_status_card.species.fletchling", ncc 0.38);
        ("sv.battle_status_card.species.ralts", ncc 0.39);
      ]
  in
  assert_that (Battle_status_card.is_open closed) (equal_to false);
  assert_that (Battle_status_card.match_target closed targets) is_none;
  assert_that (Battle_status_card.is_open no_match) (equal_to true);
  assert_that (Battle_status_card.match_target no_match targets) is_none

let () =
  run_test_tt_main
    ("Sv_readers.Battle_status_card"
    >::: [
           "builds open + target probes" >:: test_probes_count;
           "detects open card and matches fidough"
           >:: test_open_and_match_fidough;
           "rejects closed card or below-threshold scores"
           >:: test_rejects_closed_or_below_threshold;
         ])
