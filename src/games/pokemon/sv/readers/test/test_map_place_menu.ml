(* Map_place_menu on every Map app scene frame (scenes/map_app, probed into
   fixtures/scenes.probes.jsonl) and its 9 colour shifts
   (fixtures/map_app.shifted.probes.jsonl): the three-row fly menu in English
   and Traditional Chinese, the two-row "Clear destination" menu a wrong aim
   opened on 2026-12-05, the other place-menu frames, open maps and fly prompts
   with no menu; and Kitakami's Crystal Pool (kitakami-anchor), white enough to
   read as a fly menu, as the fork's detector warns (the fly reads the menu only
   once the map's frame has gone; shifted, it may read as no menu, never as the
   menu with no Fly here). *)

open OUnit2
open Matchers
open Sv_readers
module Scenes = Reader_test_scenes

type menu = Map_place_menu.t = Fly_menu | Destination_menu | No_menu
[@@deriving show]

let read (probes : (string * Wire.probe_result) list) =
  Map_place_menu.read { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let expected : (string * menu) list =
  [
    ("arena-small", No_menu);
    ("at-sea-small", No_menu);
    ("blueberry-open", No_menu);
    ("center-wing-small", No_menu);
    ("clear-destination-zh-Hant", Destination_menu);
    ("far-off-menu", Destination_menu);
    ("fly-menu-zh-Hant-small", Fly_menu);
    ("gym-card-small", No_menu);
    ("kitakami-anchor", Fly_menu);
    ("kitakami-fly-prompt-mossui", No_menu);
    ("map-fixed", No_menu);
    ("map-fixed-zh-Hant", No_menu);
    ("map-place-menu", Fly_menu);
    ("map-rotating", No_menu);
    ("map-rotating-zh-Hant", No_menu);
    (* Cream tutorial cards overlap the menu strips; Map_place_menu is read
       only after Map_screen is gone. *)
    ("map-switch-tutorial", Destination_menu);
    ("map-tutorial-page-1", Fly_menu);
    ("map-tutorial-page-4", No_menu);
    ("off-east-menu", Destination_menu);
    ("off-east-small", No_menu);
    ("off-south-menu", Destination_menu);
    ("off-south-small", No_menu);
    ("on-icon-small", No_menu);
    ("paldea-anchor", No_menu);
    ("short-north-menu", Destination_menu);
    ("short-west-menu", Destination_menu);
    ("tera-raid-small", No_menu);
    ("zoomed-out-menu-small", Fly_menu);
  ]

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let map_app_theme _ =
  let frames = load_scenes () in
  let check (frame : Scenes.scene_frame) want =
    let got = read frame.probes in
    if got = want then Ok ()
    else
      Error
        (Printf.sprintf "expected %s, got %s" (show_menu want) (show_menu got))
  in
  match Scenes.check_theme ~theme:"map_app" ~frames ~expected ~check with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

let shifted = fixture "map_app.shifted"

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length expected))

let white_map = "kitakami-anchor"

let shifted_case (path, probes) =
  let name = frame_name path in
  if name <> white_map then
    path >:: fun _ ->
    assert_that
      (List.assoc_opt name expected)
      (is_some_and (equal_to ~printer:show_menu (read probes)))
  else
    path >:: fun _ ->
    assert_that (read probes)
      (not_ (equal_to ~printer:show_menu Destination_menu))

let () =
  run_test_tt_main
    ("SV map place menu"
    >::: [
           "map_app theme expectations" >:: map_app_theme;
           "every frame shifted 9 ways" >:: every_frame_shifted;
         ]
         @ List.map shifted_case shifted)
