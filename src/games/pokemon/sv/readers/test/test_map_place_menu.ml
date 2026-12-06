(* Map_place_menu on console A's frames (images/map-place-menu and the frames
   regen_fixture.sh copies beside them): the three-row fly menu in English
   (map-place-menu) and in Traditional Chinese (a 640-wide run frame), the
   two-row "Clear destination" menu a wrong aim opened on 2026-12-05, the fixed
   map, the overworld and a fly prompt with no menu; and Kitakami's Crystal
   Pool, white enough to read as a fly menu, as the fork's detector warns (the
   fly reads the menu only once the map's frame has gone). Each frame with its
   colours shifted as another capture card might show it
   (fixtures/map-place-menu.shifted.probes.jsonl), named <shift>/<frame>, reads
   as the frame itself, but the Crystal Pool, at the edge of white: shifted, it
   may read as no menu, never as the menu with no Fly here. *)

open OUnit2
open Matchers
open Sv_readers

type menu = Map_place_menu.t = Fly_menu | Destination_menu | No_menu
[@@deriving show]

let read (probes : (string * Wire.probe_result) list) =
  Map_place_menu.read { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let expected =
  [
    ("map-place-menu", Fly_menu);
    ("fly-menu-zh-Hant-small", Fly_menu);
    ("clear-destination-zh-Hant", Destination_menu);
    ("map-fixed", No_menu);
    ("overworld-path", No_menu);
    ("kitakami-fly-prompt-mossui", No_menu);
    ("kitakami-anchor", Fly_menu);
  ]

let frames = fixture "map-place-menu"
let shifted = fixture "map-place-menu.shifted"

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length expected))

let case (path, probes) =
  path >:: fun _ ->
  assert_that
    (List.assoc_opt (frame_name path) expected)
    (is_some_and (equal_to ~printer:show_menu (read probes)))

let white_map = "kitakami-anchor"

let shifted_case ((path, probes) as frame) =
  if frame_name path <> white_map then case frame
  else
    path >:: fun _ ->
    assert_that (read probes)
      (not_ (equal_to ~printer:show_menu Destination_menu))

let () =
  run_test_tt_main
    ("SV map place menu"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
         ]
         @ List.map case frames
         @ List.map shifted_case shifted)
