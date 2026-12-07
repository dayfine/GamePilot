(* Pokecenter_snap.nearest on the icons Map_pokecenter_icons read in the
   reader's fixtures (sv/readers/test/fixtures/pokecenter-icons.probes.jsonl):
   after a long fly that ended 29 px west and 27 px south of its target, the
   target is the nearest icon, about 27 px east and 26 px north; when A's menu
   hides the target, the other Centers are out of reach; with the cursor on a
   Center, it is within a few px. *)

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

let nearest centres = Snap.nearest (List.map icon centres)

let test_off_east _ =
  let got = nearest [ (1568., 380.); (629., 417.5); (1040., 461.5) ] in
  assert_bool (show got) (close_to (26.7, 26.2) got)

let test_target_hidden _ =
  assert_that (nearest [ (1538., 620.); (599., 656.) ]) is_none

let test_on_icon _ =
  let got = nearest [ (966., 531.) ] in
  assert_bool (show got) (close_to (2., 3.) got)

let () =
  run_test_tt_main
    ("SV Pokémon Center snap"
    >::: [
           "the target Center is the nearest" >:: test_off_east;
           "the menu hides the target: none within reach" >:: test_target_hidden;
           "a Center under the cursor" >:: test_on_icon;
         ])
