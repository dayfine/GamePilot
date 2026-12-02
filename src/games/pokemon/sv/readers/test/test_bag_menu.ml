(* Sv_readers.Bag_menu: classifies Closed, Open, and Row2_selected from the top
   orange Bag header and row 2's yellow highlight bar.

   Fakes: [measurements] builds synthetic [Wire.Color_stats] probe results from
   measured console A RGB values (Scarlet, 2026-12-01, Mom's Sandwich Key Items
   screen), standing in for the daemon's two [Box_color] probes. *)

open OUnit2
open Matchers
open Sv_readers

let stats (r, g, b) : Wire.probe_result =
  Wire.Color_stats { mean = { r; g; b }; stddev = { r = 2.; g = 2.; b = 2. } }

let orange = stats (226., 107., 13.)
let purple = stats (151., 60., 228.)
let yellow = stats (250., 200., 0.)
let grey = stats (211., 216., 223.)
let sky = stats (100., 180., 240.)

let measurements header row2 : Effects.measurements =
  {
    seq = 1;
    t_ms = 0.;
    probes = [ ("sv.bag.header", header); ("sv.bag.row2", row2) ];
  }

let test_bag_states _ =
  assert_that
    (Bag_menu.read (measurements orange yellow))
    (equal_to Bag_menu.Row2_selected);
  assert_that
    (Bag_menu.read (measurements purple yellow))
    (equal_to Bag_menu.Row2_selected);
  assert_that
    (Bag_menu.read (measurements orange grey))
    (equal_to Bag_menu.Open);
  assert_that
    (Bag_menu.read (measurements purple grey))
    (equal_to Bag_menu.Open);
  assert_that
    (Bag_menu.read (measurements sky yellow))
    (equal_to Bag_menu.Closed);
  assert_that
    (Bag_menu.read { seq = 1; t_ms = 0.; probes = [] })
    (equal_to Bag_menu.Closed)

let () =
  run_test_tt_main
    ("Sv_readers.Bag_menu"
    >::: [ "closed, open, and row2 selected" >:: test_bag_states ])
