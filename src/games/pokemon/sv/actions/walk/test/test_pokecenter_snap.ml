(* Pokecenter_snap.nearest on the icons Map_pokecenter_icons read in the
   reader's fixtures (sv/readers/test/fixtures/pokecenter-icons.probes.jsonl
   and pokecenter-icons-wire.probes.jsonl): after a long fly that ended 29 px
   west and 27 px south of its target, the target is the nearest icon, about 27
   px east and 26 px north; when A's menu hides the target, the other Centers
   are out of a short fly's reach; with the cursor on a Center, it is within a
   few px.

   The reach grows with the fly's move, a quarter of it and 120 px at least:
   console A's 12.01 flies of 2026-12-11 (1427 px) ended 69 to 155 px off
   their Center, 11.01 testing-34's (1107 px) 130 px off, all taken; 11.03
   testing-13's short fly (221 px) ended by Cascarrafa, whose two Centers 142
   and 151 px off are not taken; 11.03 testing-1's takes its Center 54 px east
   over the other 176 px west. *)

open OUnit2
open Matchers
module Snap = Sv_walk.Pokecenter_snap

let icon (x, y) : Sv_readers.Map_pokecenter_icons.icon = { x; y }

let show = function
  | None -> "none"
  | Some ({ east; north } : Snap.offset) ->
      Printf.sprintf "%.1f east, %.1f north" east north

let close_to (east, north) = function
  | Some ({ east = e; north = n } : Snap.offset) ->
      Float.abs (e -. east) < 0.5 && Float.abs (n -. north) < 0.5
  | None -> false

let short_fly = Snap.reach ~move_px:175.

let nearest ?(reach = short_fly) centres =
  Snap.nearest ~reach (List.map icon centres)

let test_off_east _ =
  let got = nearest [ (1568., 380.); (629., 417.5); (1040., 461.5) ] in
  assert_bool (show got) (close_to (26.7, 26.2) got)

let test_target_hidden _ =
  assert_that (nearest [ (1538., 620.); (599., 656.) ]) is_none

let test_on_icon _ =
  let got = nearest [ (966., 531.) ] in
  assert_bool (show got) (close_to (2., 3.) got)

let twelve_01 = Snap.reach ~move_px:1427.

let test_reach_grows _ =
  assert_that short_fly (equal_to ~printer:string_of_float 120.);
  assert_that twelve_01 (equal_to ~printer:string_of_float 356.75)

let test_12_01_far_off centre (east, north) _ =
  let got = nearest ~reach:twelve_01 [ centre ] in
  assert_bool (show got) (close_to (east, north) got)

let test_11_01_far_off _ =
  let got = nearest ~reach:(Snap.reach ~move_px:1107.) [ (1350., 480.5) ] in
  assert_bool (show got) (close_to (130., 19.8) got)

let test_short_fly_far_centres_left _ =
  assert_that (nearest [ (1400.5, 431.5); (1366., 670.) ]) is_none

let test_short_fly_nearer_centre _ =
  let got = nearest [ (432., 533.); (1121., 549.5) ] in
  assert_bool (show got) (close_to (53.7, -3.2) got)

(* Zoomed out one step the map shows 2.4 times as much: an icon's offset there
   is 2.4 times as far at the default zoom. *)
let test_zoomed_out _ =
  let got = Snap.nearest_zoomed_out ~reach:twelve_01 [ icon (1186.8, 450.) ] in
  assert_bool (show got) (close_to (181.4, 72.) got)

let () =
  run_test_tt_main
    ("SV Pokémon Center snap"
    >::: [
           "the target Center is the nearest" >:: test_off_east;
           "the menu hides the target: none within reach" >:: test_target_hidden;
           "a Center under the cursor" >:: test_on_icon;
           "the reach: a quarter of the move, 120 px at least"
           >:: test_reach_grows;
           "12.01 testing-35: 138 px east, 71 px north"
           >:: test_12_01_far_off (1375., 326.) (138.3, 71.3);
           "12.01 testing-34: 128 px east, 61 px north"
           >:: test_12_01_far_off (1345., 356.) (128.3, 61.3);
           "12.01 testing-33: 36 px east, 59 px north"
           >:: test_12_01_far_off (1067.5, 362.5) (35.8, 59.2);
           "11.01 testing-34: 130 px east" >:: test_11_01_far_off;
           "11.03 testing-13: Cascarrafa's Centers are no short fly's"
           >:: test_short_fly_far_centres_left;
           "11.03 testing-1: the nearer of two Centers"
           >:: test_short_fly_nearer_centre;
           "zoomed out, offsets 2.4 times as far" >:: test_zoomed_out;
         ])
