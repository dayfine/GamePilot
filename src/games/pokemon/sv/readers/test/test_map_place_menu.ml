(* Map_place_menu on every Map app scene frame (scenes/map_app, probed into
   fixtures/scenes.probes.jsonl) and its 9 colour shifts
   (fixtures/map_app.shifted.probes.jsonl): the three-row fly menu in English
   and Traditional Chinese, the two-row "Clear destination" menu a wrong aim
   opened on 2026-12-05, the other place-menu frames, open maps and fly prompts
   with no menu, Kitakami's white Crystal Pool (kitakami-anchor) among them. And
   on a river's light grey bed (images/map-place-menu, probed into
   fixtures/cross.probes.jsonl, and its 9 colour shifts into
   fixtures/map-place-menu.shifted.probes.jsonl) and a white Pokémon close to
   the camera (the Altaria of images/dialog-box), which are no menu. *)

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
    ("kitakami-anchor", No_menu);
    ("kitakami-fly-prompt-mossui", No_menu);
    ("map-fixed", No_menu);
    ("map-fixed-zh-Hant", No_menu);
    ("map-place-menu", Fly_menu);
    ("map-rotating", No_menu);
    ("map-rotating-zh-Hant", No_menu);
    ("map-switch-tutorial", No_menu);
    ("map-tutorial-page-1", No_menu);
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

let shifted_case (path, probes) =
  path >:: fun _ ->
  assert_that
    (List.assoc_opt (frame_name path) expected)
    (is_some_and (equal_to ~printer:show_menu (read probes)))

let river_beds =
  List.filter
    (fun (path, _) ->
      Filename.basename (Filename.dirname path) = "map-place-menu")
    (fixture "cross")

let shifted_river_beds = fixture "map-place-menu.shifted"

let both_river_beds _ =
  assert_that river_beds (size_is 2);
  assert_that shifted_river_beds (size_is (9 * 2))

let white_pokemon =
  List.filter
    (fun (path, _) -> String.starts_with ~prefix:"altaria-" (frame_name path))
    (fixture "cross")

let both_white_pokemon _ = assert_that white_pokemon (size_is 2)

let no_menu (path, probes) =
  path >:: fun _ ->
  assert_that (read probes) (equal_to ~printer:show_menu No_menu)

(* The share of yellow in the bar's box or, as "under_bar", in the one below. *)
let yellow box (_, probes) =
  Option.value ~default:0.
    (Switch.Color_share.read
       { seq = 1; t_ms = 0.; probes }
       ("sv.map_place_menu_" ^ box))

let is_menu (path, _) =
  Option.value ~default:No_menu (List.assoc_opt (frame_name path) expected)
  <> No_menu

let print_headroom () =
  let menus, others = List.partition is_menu shifted in
  let others = others @ river_beds @ shifted_river_beds @ white_pokemon in
  let least box frames =
    List.fold_left (fun low f -> Float.min low (yellow box f)) 1. frames
  and most box frames =
    List.fold_left (fun high f -> Float.max high (yellow box f)) 0. frames
  in
  Printf.printf
    "map-place-menu: colours shifted, the bar's box is yellow for %.2f at \
     least on the menus and %.2f at most elsewhere (0.90 needed), the box \
     under it %.2f at most on the menus (0.10 allowed)\n\
     %!"
    (least "bar" menus) (most "bar" others) (most "under_bar" menus)

let () =
  print_headroom ();
  run_test_tt_main
    ("SV map place menu"
    >::: [
           "map_app theme expectations" >:: map_app_theme;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "both river beds are there" >:: both_river_beds;
           "no menu on a river's bed"
           >::: List.map no_menu (river_beds @ shifted_river_beds);
           "both white Pokémon are there" >:: both_white_pokemon;
           "no menu on a white Pokémon" >::: List.map no_menu white_pokemon;
         ]
         @ List.map shifted_case shifted)
